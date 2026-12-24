import not clean (second import pass ended in SIGABRT in both trees; the imported files are there)

# Ball gap measurement

Games complete (54 of 54; gap.sh itself exits 2 only because its last summary line looks for control yard logs, which do not exist). Tests running. No game file changed. Control: ddf34cd3. The native horde_stepper library did not load, so the slower script path ran.

## Games (gap.sh)
```
0.6-start1 exit 0, script errors 0, contact watch 0: 1 hull 100, dead at 72.9, first hit at 58.7, first machine within 25 m at 53.8, hits 11 
2.0-start1 exit 0, script errors 0, contact watch 0: 1 hull 100, dead at 82.7, first hit at 58.8, first machine within 25 m at 53.8, hits 11 
2.4-start1 exit 0, script errors 0, contact watch 0: 1 hull 100, dead at 85.5, first hit at 58.8, first machine within 25 m at 53.8, hits 11 
0.6-start2 exit 0, script errors 0, contact watch 0: 2 hull 100, dead at 95.6, first hit at 82.6, first machine within 25 m at 79.3, hits 11 
2.4-start2 exit 0, script errors 0, contact watch 0: 2 hull 100, dead at 113.3, first hit at 82.8, first machine within 25 m at 79.3, hits 11 
2.0-start2 exit 0, script errors 0, contact watch 0: 2 hull 100, dead at 109.7, first hit at 82.8, first machine within 25 m at 79.3, hits 11 
control-start1 exit 0, script errors 0, contact watch 0: 1 hull 100, dead at -1.0, first hit at 178.4, first machine within 25 m at 53.8, hits 14 
0.6-start3 exit 0, script errors 0, contact watch 0: 3 hull 100, dead at 49.7, first hit at 36.8, first machine within 25 m at 31.6, hits 11 
2.4-start3 exit 0, script errors 0, contact watch 0: 3 hull 100, dead at 60.0, first hit at 36.8, first machine within 25 m at 31.6, hits 11 
2.0-start3 exit 0, script errors 0, contact watch 0: 3 hull 100, dead at 56.9, first hit at 36.8, first machine within 25 m at 31.6, hits 11 
control-start3 exit 0, script errors 0, contact watch 0: 3 hull 100, dead at 102.8, first hit at 53.6, first machine within 25 m at 31.6, hits 12 
control-start2 exit 0, script errors 0, contact watch 0: 2 hull 100, dead at 236.1, first hit at 181.2, first machine within 25 m at 162.1, hits 23 
0.6-start4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 154.3, first hit at 141.3, first machine within 25 m at 136.3, hits 11 
2.4-start4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 194.8, first hit at 141.3, first machine within 25 m at 136.3, hits 11 
0.6-start5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 77.9, first hit at 65.7, first machine within 25 m at 62.4, hits 11 
2.4-start5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 104.9, first hit at 66.1, first machine within 25 m at 62.4, hits 11 
2.0-start4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 169.0, first hit at 141.3, first machine within 25 m at 136.3, hits 11 
control-start4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at -1.0, first hit at 178.0, first machine within 25 m at 136.3, hits 18 
2.4-start6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 83.0, first hit at 48.0, first machine within 25 m at 42.8, hits 11 
2.0-start5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 99.9, first hit at 66.1, first machine within 25 m at 62.4, hits 11 
0.6-start6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 61.6, first hit at 47.9, first machine within 25 m at 42.8, hits 11 
2.0-start6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 77.3, first hit at 48.0, first machine within 25 m at 42.8, hits 11 
0.6-roll1-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
control-start5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 238.4, first hit at 181.2, first machine within 25 m at 182.3, hits 18 
2.4-roll1-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
0.6-roll4-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
2.4-roll4-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
0.6-roll7-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
control-start6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 213.3, first hit at 181.2, first machine within 25 m at 42.8, hits 14 
2.4-roll7-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
0.6-roll1-14 exit 0, script errors 0, contact watch 0:  hits 2, of them heat 0, near misses 20
2.4-roll1-14 exit 0, script errors 0, contact watch 0:  hits 2, of them heat 0, near misses 20
0.6-roll4-14 exit 0, script errors 0, contact watch 0:  hits 1, of them heat 0, near misses 19
2.4-roll4-14 exit 0, script errors 0, contact watch 0:  hits 1, of them heat 0, near misses 19
0.6-roll7-14 exit 0, script errors 0, contact watch 0:  hits 3, of them heat 0, near misses 20
2.4-yard1 exit 0, script errors 0, contact watch 0: 1 hull 100, dead at 30.6, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-roll7-14 exit 0, script errors 0, contact watch 0:  hits 3, of them heat 0, near misses 20
0.6-yard1 exit 0, script errors 0, contact watch 0: 1 hull 100, dead at 14.3, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard1 exit 0, script errors 0, contact watch 0: 1 hull 100, dead at 25.8, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
0.6-yard2 exit 0, script errors 0, contact watch 0: 2 hull 100, dead at 13.7, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-yard2 exit 0, script errors 0, contact watch 0: 2 hull 100, dead at 23.4, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard2 exit 0, script errors 0, contact watch 0: 2 hull 100, dead at 25.8, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
0.6-yard3 exit 0, script errors 0, contact watch 0: 3 hull 100, dead at 14.3, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-yard3 exit 0, script errors 0, contact watch 0: 3 hull 100, dead at 30.6, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard3 exit 0, script errors 0, contact watch 0: 3 hull 100, dead at 25.8, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
0.6-yard4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 13.0, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-yard4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 30.6, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 25.8, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-yard5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 23.5, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
0.6-yard5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 15.7, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 25.9, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
0.6-yard6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 14.2, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-yard6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 30.7, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 25.9, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
== rolling, 0.6 against 2.4: the same lines?
pace 10 seed 1 identical
pace 10 seed 4 identical
pace 10 seed 7 identical
pace 14 seed 1 identical
pace 14 seed 4 identical
pace 14 seed 7 identical
== who hit, start
0.6-start1:      11 chaser 
0.6-start2:      11 chaser 
0.6-start3:      11 chaser 
0.6-start4:      11 chaser 
0.6-start5:      11 chaser 
0.6-start6:       1 boom_tender      10 chaser 
2.0-start1:      11 chaser 
2.0-start2:      11 chaser 
2.0-start3:      10 chaser       1 hooker 
2.0-start4:      11 chaser 
2.0-start5:      11 chaser 
2.0-start6:       2 boom_tender       9 chaser 
2.4-start1:      11 chaser 
2.4-start2:      11 chaser 
2.4-start3:      10 chaser       1 hooker 
2.4-start4:       8 chaser       3 silt_boil 
2.4-start5:      11 chaser 
2.4-start6:       2 boom_tender       9 chaser 
control-start1:       2 boom_tender       8 chaser       1 lobber       1 ramp_flipper       2 silt_boil 
control-start2:       6 boom_tender       5 chaser       6 hooker       1 lobber       3 ramp_flipper       2 silt_boil 
control-start3:       2 chaser      10 hooker 
control-start4:      11 chaser       5 lobber       1 ramp_flipper       1 silt_boil 
control-start5:       5 chaser       3 lobber       1 plated_brute       7 ramp_flipper       2 silt_boil 
control-start6:       1 boom_tender       6 chaser       1 hooker       1 plated_brute       2 ramp_flipper       3 silt_boil 
== longest stay in a state, start and yard together
0.6 boom_tender live: longest 0.36 s, warning shown 100% of the time
0.6 boom_tender roam: longest 78.56 s, warning shown 0% of the time
0.6 boom_tender warn: longest 1.11 s, warning shown 100% of the time
0.6 chaser chase: longest 154.32 s, warning shown 0% of the time
0.6 chaser gather: longest 0.31 s, warning shown 0% of the time
0.6 chaser lunge: longest 0.34 s, warning shown 100% of the time
0.6 chaser recover: longest 0.76 s, warning shown 0% of the time
0.6 chaser windup: longest 0.61 s, warning shown 100% of the time
0.6 hooker roam: longest 108.32 s, warning shown 0% of the time
0.6 plated_brute roam: longest 154.32 s, warning shown 0% of the time
0.6 ramp_flipper roam: longest 63.31 s, warning shown 0% of the time
0.6 warden idle: longest 154.32 s, warning shown 0% of the time
2.0 boom_tender live: longest 0.53 s, warning shown 60% of the time
2.0 boom_tender roam: longest 92.69 s, warning shown 0% of the time
2.0 boom_tender warn: longest 1.11 s, warning shown 100% of the time
2.0 chaser chase: longest 169.03 s, warning shown 0% of the time
2.0 chaser gather: longest 0.31 s, warning shown 0% of the time
2.0 chaser lunge: longest 0.34 s, warning shown 100% of the time
2.0 chaser recover: longest 0.76 s, warning shown 0% of the time
2.0 chaser windup: longest 0.61 s, warning shown 100% of the time
2.0 hooker live: longest 0.01 s, warning shown 100% of the time
2.0 hooker roam: longest 123.03 s, warning shown 0% of the time
2.0 hooker warn: longest 1.01 s, warning shown 100% of the time
2.0 mag_trapper roam: longest 6.56 s, warning shown 0% of the time
2.0 plated_brute roam: longest 169.03 s, warning shown 0% of the time
2.0 ramp_flipper roam: longest 78.02 s, warning shown 0% of the time
2.0 warden idle: longest 169.03 s, warning shown 0% of the time
2.4 boom_tender live: longest 0.53 s, warning shown 60% of the time
2.4 boom_tender roam: longest 107.58 s, warning shown 0% of the time
2.4 boom_tender warn: longest 1.11 s, warning shown 100% of the time
2.4 chaser chase: longest 194.84 s, warning shown 0% of the time
2.4 chaser gather: longest 0.31 s, warning shown 0% of the time
2.4 chaser lunge: longest 0.34 s, warning shown 100% of the time
2.4 chaser recover: longest 0.76 s, warning shown 0% of the time
2.4 chaser windup: longest 0.61 s, warning shown 100% of the time
2.4 hooker live: longest 0.01 s, warning shown 100% of the time
2.4 hooker roam: longest 148.84 s, warning shown 0% of the time
2.4 hooker warn: longest 1.01 s, warning shown 100% of the time
2.4 mag_trapper roam: longest 13.84 s, warning shown 0% of the time
2.4 plated_brute roam: longest 194.84 s, warning shown 0% of the time
2.4 ramp_flipper roam: longest 103.83 s, warning shown 0% of the time
2.4 warden idle: longest 194.84 s, warning shown 0% of the time
control boom_tender live: longest 0.86 s, warning shown 93% of the time
control boom_tender roam: longest 177.26 s, warning shown 0% of the time
control boom_tender warn: longest 1.11 s, warning shown 100% of the time
control chaser chase: longest 240.00 s, warning shown 0% of the time
control chaser lunge: longest 0.42 s, warning shown 100% of the time
control chaser recover: longest 1.06 s, warning shown 0% of the time
control chaser windup: longest 0.71 s, warning shown 100% of the time
control hooker live: longest 0.40 s, warning shown 100% of the time
control hooker roam: longest 194.00 s, warning shown 0% of the time
control hooker warn: longest 1.01 s, warning shown 100% of the time
control mag_trapper live: longest 3.66 s, warning shown 100% of the time
control mag_trapper roam: longest 101.99 s, warning shown 0% of the time
control mag_trapper warn: longest 1.11 s, warning shown 100% of the time
control plated_brute live: longest 0.74 s, warning shown 100% of the time
control plated_brute roam: longest 240.00 s, warning shown 0% of the time
control plated_brute warn: longest 1.11 s, warning shown 100% of the time
control ramp_flipper live: longest 0.40 s, warning shown 100% of the time
control ramp_flipper roam: longest 193.89 s, warning shown 0% of the time
control ramp_flipper warn: longest 1.01 s, warning shown 100% of the time
control warden idle: longest 240.00 s, warning shown 0% of the time
```
## Tests (tests.sh)
```
not started yet
```

Note: a second session ran this same job and already held claude/ball-gap, so this copy is on claude/ball-gap-2. Neither branch was overwritten.
