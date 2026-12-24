import not clean (second import pass ended in SIGABRT in both trees; the imported files are there)

# Ball gap measurement

Partial: 12 of 54 games; tests not started. No game file changed. Control: ddf34cd3. The native horde_stepper library did not load, so the slower script path ran.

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
```
## Tests (tests.sh)
```
not started yet
```

Note: a second session ran this same job and already held claude/ball-gap, so this copy is on claude/ball-gap-2. Neither branch was overwritten.
