# Cloud report: ball ring and faults

Measurement only. No game file changed, so nothing changes for a player. "mine" is bc543c3b (scratch/measure-1224); "control" is accca08cc2be6d291ac7defe0474e8c4c7a13ea2.

**Faults:** all 5 planted faults turned their test red (FAULT SEEN).

**Ring:** 32 games, all exit 0, no SCRIPT ERROR or "Solid contact" line in any game or fault log. Each pack is 4 machines.

| mean of 8 games | beaten | machine hits | heat hits |
|---|---|---|---|
| fair, mine | 4.0 | 0.6 | 0.0 |
| fair, control | 2.9 | 0.0 | 4.4 |
| forced, mine | 4.0 | 0.6 | 0.0 |
| forced, control | 4.0 | 0.0 | 0.2 |

So in the fair ring mine beats every machine every time, where control beat 23 of 32. Chasers now land a hit now and then (10 hits over 16 games, none in control).

**Not proven:** feel, pictures, sound and frame times (no screen). The native horde_stepper library does not load here (GLIBC too old), so both sides ran the slower script path. The game tests that the faults target were not run unbroken here.

**Set-up note:** in both trees the import ended in SIGABRT (import script's second pass, and again with a direct import). All expected imported files exist (4964 mine, 4973 control).

## Fault output
```
fault finish
[chaser at 14 m/s, 0.0 m off its middle: the ram takes the little that is left] { "rams": 1, "kills": 0, "left": 22.3398336029053, "first": 31.9140480041504 } -> FAIL
[chaser at 14 m/s, 1.0 m off its middle: the ram takes the little that is left] { "rams": 1, "kills": 0, "left": 22.3255888175964, "first": 31.8936983108521 } -> FAIL
[chaser at 14 m/s, 1.9 m off its middle: the ram takes the little that is left] { "rams": 1, "kills": 0, "left": 22.2808679676056, "first": 31.8298113822937 } -> FAIL
[chaser at 25 m/s, 0.0 m off its middle: the ram takes the little that is left] { "rams": 1, "kills": 0, "left": 32.30518825531, "first": 46.1502689361572 } -> FAIL
[chaser at 25 m/s, 1.0 m off its middle: the ram takes the little that is left] { "rams": 1, "kills": 0, "left": 32.292875289917, "first": 46.1326789855957 } -> FAIL
[chaser at 25 m/s, 1.9 m off its middle: the ram takes the little that is left] { "rams": 1, "kills": 0, "left": 32.2340840911865, "first": 46.0486915588379 } -> FAIL
ram_finishes_test: FAIL (6 of 29 checks)
FAULT SEEN
(fault finish exit 0, 18:23:19)
fault strong
[elite chaser at 23 m/s, 0.0 m off its middle: stands] dead true, health 0 of 1000000 -> FAIL
[elite pack chaser at 23 m/s, 0.0 m off its middle: stands] dead true, health 0 of 1000000 -> FAIL
[leader chaser at 23 m/s, 0.0 m off its middle: stands] dead true, health 0 of 1000000 -> FAIL
[plated chaser at 23 m/s, 0.0 m off its middle: stands] dead true, health 0 of 1000000 -> FAIL
ram_survivor_test: FAIL (4 of 49 checks)
FAULT SEEN
(fault strong exit 0, 18:24:39)
fault lone
[lone chaser at 23 m/s, 0.0 m off its middle: breaks] dead false, health 999938 of 1000000 -> FAIL
ram_survivor_test: FAIL (1 of 49 checks)
FAULT SEEN
(fault lone exit 0, 18:25:57)
fault never
[60 Hz: round a pack, chasers strike at the ball itself] 0 blows -> FAIL
chaser_circled_test: FAIL (1 of 8 checks)
FAULT SEEN
(fault never exit 0, 18:27:16)
fault turn
[60 Hz: a ball that rolls straight past at 8 m/s sets nobody off] 247 times, nearest 1.9 m -> FAIL
chaser_circled_test: FAIL (1 of 8 checks)
FAULT SEEN
(fault turn exit 0, 18:28:33)
```

## result.txt
```
mine fair 2 exit 0, script errors 0, the contact watch spoke 0 times
mine fair 1 exit 0, script errors 0, the contact watch spoke 0 times
control fair 2 exit 0, script errors 0, the contact watch spoke 0 times
control fair 1 exit 0, script errors 0, the contact watch spoke 0 times
mine fair 3 exit 0, script errors 0, the contact watch spoke 0 times
mine fair 4 exit 0, script errors 0, the contact watch spoke 0 times
control fair 4 exit 0, script errors 0, the contact watch spoke 0 times
control fair 3 exit 0, script errors 0, the contact watch spoke 0 times
mine fair 5 exit 0, script errors 0, the contact watch spoke 0 times
mine fair 6 exit 0, script errors 0, the contact watch spoke 0 times
control fair 5 exit 0, script errors 0, the contact watch spoke 0 times
control fair 6 exit 0, script errors 0, the contact watch spoke 0 times
mine fair 7 exit 0, script errors 0, the contact watch spoke 0 times
mine fair 8 exit 0, script errors 0, the contact watch spoke 0 times
control fair 7 exit 0, script errors 0, the contact watch spoke 0 times
control fair 8 exit 0, script errors 0, the contact watch spoke 0 times
mine forced 1 exit 0, script errors 0, the contact watch spoke 0 times
control forced 1 exit 0, script errors 0, the contact watch spoke 0 times
mine forced 2 exit 0, script errors 0, the contact watch spoke 0 times
control forced 2 exit 0, script errors 0, the contact watch spoke 0 times
mine forced 3 exit 0, script errors 0, the contact watch spoke 0 times
control forced 3 exit 0, script errors 0, the contact watch spoke 0 times
mine forced 4 exit 0, script errors 0, the contact watch spoke 0 times
control forced 4 exit 0, script errors 0, the contact watch spoke 0 times
mine forced 5 exit 0, script errors 0, the contact watch spoke 0 times
control forced 5 exit 0, script errors 0, the contact watch spoke 0 times
mine forced 6 exit 0, script errors 0, the contact watch spoke 0 times
control forced 6 exit 0, script errors 0, the contact watch spoke 0 times
mine forced 7 exit 0, script errors 0, the contact watch spoke 0 times
control forced 7 exit 0, script errors 0, the contact watch spoke 0 times
mine forced 8 exit 0, script errors 0, the contact watch spoke 0 times
control forced 8 exit 0, script errors 0, the contact watch spoke 0 times
control fair 1 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 3} 
control fair 2 {'beaten': 3, 'hits by machines': 0, 'hits by heat': 4} 
control fair 3 {'beaten': 2, 'hits by machines': 0, 'hits by heat': 6} 
control fair 4 {'beaten': 1, 'hits by machines': 0, 'hits by heat': 7} 
control fair 5 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 4} 
control fair 6 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 3} 
control fair 7 {'beaten': 2, 'hits by machines': 0, 'hits by heat': 5} 
control fair 8 {'beaten': 3, 'hits by machines': 0, 'hits by heat': 3} 
control forced 1 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 1} 
control forced 2 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 1} 
control forced 3 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
control forced 4 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
control forced 5 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
control forced 6 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
control forced 7 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
control forced 8 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
mine fair 1 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
mine fair 2 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
mine fair 3 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
mine fair 4 {'beaten': 4, 'hits by machines': 1, 'hits by heat': 0} 
mine fair 5 {'beaten': 4, 'hits by machines': 2, 'hits by heat': 0} 
mine fair 6 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
mine fair 7 {'beaten': 4, 'hits by machines': 1, 'hits by heat': 0} 
mine fair 8 {'beaten': 4, 'hits by machines': 1, 'hits by heat': 0} 
mine forced 1 {'beaten': 4, 'hits by machines': 1, 'hits by heat': 0} 
mine forced 2 {'beaten': 4, 'hits by machines': 1, 'hits by heat': 0} 
mine forced 3 {'beaten': 4, 'hits by machines': 1, 'hits by heat': 0} 
mine forced 4 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
mine forced 5 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
mine forced 6 {'beaten': 4, 'hits by machines': 1, 'hits by heat': 0} 
mine forced 7 {'beaten': 4, 'hits by machines': 0, 'hits by heat': 0} 
mine forced 8 {'beaten': 4, 'hits by machines': 1, 'hits by heat': 0} 
MEAN fair control n=8 beaten 2.9 (1 to 4), hits by machines 0.0 (0 to 0), hits by heat 4.4 (3 to 7)
MEAN fair mine n=8 beaten 4.0 (4 to 4), hits by machines 0.6 (0 to 2), hits by heat 0.0 (0 to 0)
MEAN forced control n=8 beaten 4.0 (4 to 4), hits by machines 0.0 (0 to 0), hits by heat 0.2 (0 to 1)
MEAN forced mine n=8 beaten 4.0 (4 to 4), hits by machines 0.6 (0 to 1), hits by heat 0.0 (0 to 0)
```
