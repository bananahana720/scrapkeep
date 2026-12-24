# Cloud report: ball ring and faults (halfway)

Branch from scratch/measure-1224; comparison commit accca08cc2be6d291ac7defe0474e8c4c7a13ea2. No game file changed.

All 5 planted faults seen. No SCRIPT ERROR or "Solid contact" line in the fault logs. The native horde_stepper library does not load here (GLIBC too old), so the slower script path ran.
Import: the script's second pass and a direct import both ended in SIGABRT in the main tree; all 4964 imported files exist. Second tree import and the 32-game ring are still to run.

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
