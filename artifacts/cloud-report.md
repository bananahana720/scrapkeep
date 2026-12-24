# Ball standing: mine (scratch/measure-1224, bc543c3b) against control (accca08c)

All 48 games finished with exit 0. No SCRIPT ERROR line and no "Solid contact" line in any log. No game file was changed.

| Ball that only stands, 6 places each | mine | control |
|---|---|---|
| start: dies at, mean (range), s | 73.9 (50.0 to 109.2) | 102.0 (86.5 to 110.4) |
| yard: dies at, s | all six, 13.0 to 15.7 | two at 38.2; four alive at 240 |
| idle, 30 s: times hit, mean (range) | 21.0 (18 to 22) | 5.7 (4 to 9) |
| idle: machines beaten without a shot | 0 | 3 |
| idle: farthest the ball was moved, mean, m | 12.3 | 65.9 |
| firing, 30 s: times hit, mean (range) | 1.0 (0 to 6) | 0.2 (0 to 1) |
| firing: machines beaten | 4 | 4 |

Read with care:
- The fast crowd library (horde_stepper) did not load in any game; the slower script path ran on both sides.
- To meet the time limit, I ran the games with all.sh's own one.sh and sum.py, not all.sh itself: mine first (three at a time, while control imported), then control (four at a time). Line order in result.txt differs for that reason.
- Each tree's second import pass aborted at editor shutdown (SIGABRT), so no import stamp was written. Every asset has its imported output in both trees.
- "-1.0" in a LIFE END line means it never happened.

Not proven: how it looks or feels (no screen here), and no cause for the differences was looked for.

## result.txt
```
mine start 3 exit 0, script errors 0, the contact watch spoke 0 times
mine start 3 LIFE HIT 32.2 hull -10 armour -0 by silt_boil
mine start 3 LIFE HIT 36.8 hull -10 armour -0 by chaser
mine start 3 LIFE HIT 37.5 hull -10 armour -0 by silt_boil
mine start 3 LIFE HIT 38.5 hull -10 armour -0 by chaser
mine start 3 LIFE HIT 40.1 hull -10 armour -0 by chaser
mine start 3 LIFE HIT 41.2 hull -10 armour -0 by chaser
mine start 3 LIFE HIT 42.4 hull -10 armour -0 by chaser
mine start 3 LIFE HIT 43.4 hull -10 armour -0 by silt_boil
mine start 3 LIFE HIT 45.8 hull -9 armour -1 by chaser
mine start 3 LIFE HIT 48.2 hull -9 armour -1 by chaser
mine start 3 LIFE HIT 50.0 hull -2 armour -0 by silt_boil
mine start 3 LIFE END start 3 hull 100, dead at 50.0, first hit at 32.2, first machine within 25 m at 31.6, hits 11
mine start 1 exit 0, script errors 0, the contact watch spoke 0 times
mine start 1 LIFE HIT 47.2 hull -10 armour -0 by silt_boil
mine start 1 LIFE HIT 53.0 hull -10 armour -0 by silt_boil
mine start 1 LIFE HIT 58.7 hull -10 armour -0 by chaser
mine start 1 LIFE HIT 60.1 hull -10 armour -0 by silt_boil
mine start 1 LIFE HIT 61.5 hull -10 armour -0 by chaser
mine start 1 LIFE HIT 62.7 hull -10 armour -0 by chaser
mine start 1 LIFE HIT 63.8 hull -10 armour -0 by chaser
mine start 1 LIFE HIT 64.9 hull -10 armour -0 by chaser
mine start 1 LIFE HIT 65.6 hull -10 armour -0 by silt_boil
mine start 1 LIFE HIT 66.8 hull -10 armour -0 by chaser
mine start 1 LIFE HIT 68.2 hull -0 armour -0 by chaser
mine start 1 LIFE END start 1 hull 100, dead at 68.2, first hit at 47.2, first machine within 25 m at 53.8, hits 11
mine start 2 exit 0, script errors 0, the contact watch spoke 0 times
mine start 2 LIFE HIT 21.7 hull -10 armour -0 by silt_boil
mine start 2 LIFE HIT 27.7 hull -10 armour -0 by silt_boil
mine start 2 LIFE HIT 34.4 hull -10 armour -0 by silt_boil
mine start 2 LIFE HIT 40.2 hull -10 armour -0 by silt_boil
mine start 2 LIFE HIT 47.0 hull -10 armour -0 by silt_boil
mine start 2 LIFE HIT 53.9 hull -10 armour -0 by silt_boil
mine start 2 LIFE HIT 60.7 hull -10 armour -0 by silt_boil
mine start 2 LIFE HIT 67.1 hull -10 armour -0 by silt_boil
mine start 2 LIFE HIT 73.9 hull -10 armour -0 by silt_boil
mine start 2 LIFE HIT 80.5 hull -10 armour -0 by silt_boil
mine start 2 LIFE HIT 82.6 hull -0 armour -0 by chaser
mine start 2 LIFE END start 2 hull 100, dead at 82.6, first hit at 21.7, first machine within 25 m at 79.3, hits 11
mine start 6 exit 0, script errors 0, the contact watch spoke 0 times
mine start 6 LIFE HIT 37.4 hull -10 armour -0 by silt_boil
mine start 6 LIFE HIT 44.3 hull -10 armour -0 by silt_boil
mine start 6 LIFE HIT 47.9 hull -10 armour -0 by chaser
mine start 6 LIFE HIT 49.0 hull -10 armour -0 by chaser
mine start 6 LIFE HIT 50.7 hull -10 armour -0 by chaser
mine start 6 LIFE HIT 51.7 hull -10 armour -0 by chaser
mine start 6 LIFE HIT 52.9 hull -10 armour -0 by chaser
mine start 6 LIFE HIT 54.5 hull -10 armour -0 by chaser
mine start 6 LIFE HIT 55.7 hull -10 armour -0 by chaser
mine start 6 LIFE HIT 56.9 hull -10 armour -0 by chaser
mine start 6 LIFE HIT 58.2 hull -0 armour -0 by chaser
mine start 6 LIFE END start 6 hull 100, dead at 58.2, first hit at 37.4, first machine within 25 m at 42.8, hits 11
mine start 5 exit 0, script errors 0, the contact watch spoke 0 times
mine start 5 LIFE HIT 47.2 hull -10 armour -0 by silt_boil
mine start 5 LIFE HIT 54.4 hull -10 armour -0 by silt_boil
mine start 5 LIFE HIT 60.3 hull -10 armour -0 by silt_boil
mine start 5 LIFE HIT 65.5 hull -10 armour -0 by silt_boil
mine start 5 LIFE HIT 66.7 hull -10 armour -0 by chaser
mine start 5 LIFE HIT 68.0 hull -10 armour -0 by chaser
mine start 5 LIFE HIT 69.1 hull -10 armour -0 by chaser
mine start 5 LIFE HIT 70.3 hull -10 armour -0 by chaser
mine start 5 LIFE HIT 71.4 hull -10 armour -0 by chaser
mine start 5 LIFE HIT 72.6 hull -10 armour -0 by silt_boil
mine start 5 LIFE HIT 75.0 hull -0 armour -0 by chaser
mine start 5 LIFE END start 5 hull 100, dead at 75.0, first hit at 47.2, first machine within 25 m at 62.3, hits 11
mine start 4 exit 0, script errors 0, the contact watch spoke 0 times
mine start 4 LIFE HIT 46.2 hull -10 armour -0 by silt_boil
mine start 4 LIFE HIT 53.2 hull -10 armour -0 by silt_boil
mine start 4 LIFE HIT 59.7 hull -10 armour -0 by silt_boil
mine start 4 LIFE HIT 66.7 hull -10 armour -0 by silt_boil
mine start 4 LIFE HIT 73.4 hull -10 armour -0 by silt_boil
mine start 4 LIFE HIT 79.9 hull -10 armour -0 by silt_boil
mine start 4 LIFE HIT 85.3 hull -10 armour -0 by silt_boil
mine start 4 LIFE HIT 92.5 hull -10 armour -0 by silt_boil
mine start 4 LIFE HIT 97.9 hull -10 armour -0 by silt_boil
mine start 4 LIFE HIT 103.4 hull -10 armour -0 by silt_boil
mine start 4 LIFE HIT 109.2 hull -0 armour -0 by silt_boil
mine start 4 LIFE END start 4 hull 100, dead at 109.2, first hit at 46.2, first machine within 25 m at -1.0, hits 11
mine yard 1 exit 0, script errors 0, the contact watch spoke 0 times
mine yard 1 LIFE HIT 1.8 hull -10 armour -0 by chaser
mine yard 1 LIFE HIT 2.9 hull -10 armour -0 by chaser
mine yard 1 LIFE HIT 5.0 hull -10 armour -0 by chaser
mine yard 1 LIFE HIT 5.7 hull -10 armour -0 by lobber
mine yard 1 LIFE HIT 8.1 hull -10 armour -0 by chaser
mine yard 1 LIFE HIT 9.4 hull -10 armour -0 by chaser
mine yard 1 LIFE HIT 10.4 hull -10 armour -0 by chaser
mine yard 1 LIFE HIT 11.3 hull -10 armour -0 by lobber
mine yard 1 LIFE HIT 13.1 hull -10 armour -0 by chaser
mine yard 1 LIFE HIT 14.3 hull -10 armour -0 by chaser
mine yard 1 LIFE END yard 1 hull 100, dead at 14.3, first hit at 1.8, first machine within 25 m at 0.0, hits 10
mine yard 2 exit 0, script errors 0, the contact watch spoke 0 times
mine yard 2 LIFE HIT 1.8 hull -10 armour -0 by chaser
mine yard 2 LIFE HIT 2.9 hull -10 armour -0 by chaser
mine yard 2 LIFE HIT 4.6 hull -10 armour -0 by chaser
mine yard 2 LIFE HIT 5.7 hull -10 armour -0 by lobber
mine yard 2 LIFE HIT 7.5 hull -10 armour -0 by chaser
mine yard 2 LIFE HIT 8.8 hull -10 armour -0 by chaser
mine yard 2 LIFE HIT 9.8 hull -10 armour -0 by chaser
mine yard 2 LIFE HIT 10.7 hull -10 armour -0 by lobber
mine yard 2 LIFE HIT 12.5 hull -10 armour -0 by chaser
mine yard 2 LIFE HIT 13.7 hull -10 armour -0 by chaser
mine yard 2 LIFE END yard 2 hull 100, dead at 13.7, first hit at 1.8, first machine within 25 m at 0.0, hits 10
mine yard 3 exit 0, script errors 0, the contact watch spoke 0 times
mine yard 3 LIFE HIT 1.8 hull -10 armour -0 by chaser
mine yard 3 LIFE HIT 2.9 hull -10 armour -0 by chaser
mine yard 3 LIFE HIT 4.5 hull -10 armour -0 by lobber
mine yard 3 LIFE HIT 5.2 hull -10 armour -0 by chaser
mine yard 3 LIFE HIT 6.4 hull -10 armour -0 by chaser
mine yard 3 LIFE HIT 7.6 hull -10 armour -0 by lobber
mine yard 3 LIFE HIT 10.1 hull -10 armour -0 by chaser
mine yard 3 LIFE HIT 11.2 hull -10 armour -0 by lobber
mine yard 3 LIFE HIT 13.1 hull -10 armour -0 by chaser
mine yard 3 LIFE HIT 14.3 hull -10 armour -0 by chaser
mine yard 3 LIFE END yard 3 hull 100, dead at 14.3, first hit at 1.8, first machine within 25 m at 0.0, hits 10
mine yard 4 exit 0, script errors 0, the contact watch spoke 0 times
mine yard 4 LIFE HIT 1.8 hull -10 armour -0 by chaser
mine yard 4 LIFE HIT 3.6 hull -10 armour -0 by chaser
mine yard 4 LIFE HIT 4.8 hull -10 armour -0 by lobber
mine yard 4 LIFE HIT 5.4 hull -10 armour -0 by chaser
mine yard 4 LIFE HIT 6.7 hull -10 armour -0 by chaser
mine yard 4 LIFE HIT 7.9 hull -10 armour -0 by lobber
mine yard 4 LIFE HIT 8.6 hull -10 armour -0 by chaser
mine yard 4 LIFE HIT 9.7 hull -10 armour -0 by chaser
mine yard 4 LIFE HIT 11.0 hull -10 armour -0 by chaser
mine yard 4 LIFE HIT 13.0 hull -10 armour -0 by chaser
mine yard 4 LIFE END yard 4 hull 100, dead at 13.0, first hit at 1.8, first machine within 25 m at 0.0, hits 10
mine yard 5 exit 0, script errors 0, the contact watch spoke 0 times
mine yard 5 LIFE HIT 1.8 hull -10 armour -0 by chaser
mine yard 5 LIFE HIT 3.6 hull -10 armour -0 by chaser
mine yard 5 LIFE HIT 4.7 hull -10 armour -0 by chaser
mine yard 5 LIFE HIT 6.9 hull -10 armour -0 by chaser
mine yard 5 LIFE HIT 8.2 hull -10 armour -0 by chaser
mine yard 5 LIFE HIT 10.1 hull -10 armour -0 by lobber
mine yard 5 LIFE HIT 10.7 hull -10 armour -0 by chaser
mine yard 5 LIFE HIT 11.9 hull -10 armour -0 by chaser
mine yard 5 LIFE HIT 14.5 hull -10 armour -0 by chaser
mine yard 5 LIFE HIT 15.7 hull -10 armour -0 by chaser
mine yard 5 LIFE END yard 5 hull 100, dead at 15.7, first hit at 1.8, first machine within 25 m at 0.0, hits 10
mine yard 6 exit 0, script errors 0, the contact watch spoke 0 times
mine yard 6 LIFE HIT 1.8 hull -10 armour -0 by chaser
mine yard 6 LIFE HIT 3.6 hull -10 armour -0 by chaser
mine yard 6 LIFE HIT 5.1 hull -10 armour -0 by chaser
mine yard 6 LIFE HIT 6.9 hull -10 armour -0 by chaser
mine yard 6 LIFE HIT 8.2 hull -10 armour -0 by chaser
mine yard 6 LIFE HIT 9.2 hull -10 armour -0 by chaser
mine yard 6 LIFE HIT 10.1 hull -10 armour -0 by lobber
mine yard 6 LIFE HIT 11.9 hull -10 armour -0 by chaser
mine yard 6 LIFE HIT 13.1 hull -10 armour -0 by chaser
mine yard 6 LIFE HIT 14.2 hull -10 armour -0 by chaser
mine yard 6 LIFE END yard 6 hull 100, dead at 14.2, first hit at 1.8, first machine within 25 m at 0.0, hits 10
mine idle 1 exit 0, script errors 0, the contact watch spoke 0 times
mine idle 2 exit 0, script errors 0, the contact watch spoke 0 times
mine idle 3 exit 0, script errors 0, the contact watch spoke 0 times
mine idle 4 exit 0, script errors 0, the contact watch spoke 0 times
mine idle 5 exit 0, script errors 0, the contact watch spoke 0 times
mine idle 6 exit 0, script errors 0, the contact watch spoke 0 times
mine firing 1 exit 0, script errors 0, the contact watch spoke 0 times
mine firing 2 exit 0, script errors 0, the contact watch spoke 0 times
mine firing 3 exit 0, script errors 0, the contact watch spoke 0 times
mine firing 4 exit 0, script errors 0, the contact watch spoke 0 times
mine firing 5 exit 0, script errors 0, the contact watch spoke 0 times
mine firing 6 exit 0, script errors 0, the contact watch spoke 0 times
control start 2 exit 0, script errors 0, the contact watch spoke 0 times
control start 2 LIFE HIT 21.7 hull -10 armour -0 by silt_boil
control start 2 LIFE HIT 27.7 hull -10 armour -0 by silt_boil
control start 2 LIFE HIT 34.4 hull -10 armour -0 by silt_boil
control start 2 LIFE HIT 40.2 hull -10 armour -0 by silt_boil
control start 2 LIFE HIT 47.0 hull -10 armour -0 by silt_boil
control start 2 LIFE HIT 53.9 hull -10 armour -0 by silt_boil
control start 2 LIFE HIT 60.7 hull -10 armour -0 by silt_boil
control start 2 LIFE HIT 67.1 hull -10 armour -0 by silt_boil
control start 2 LIFE HIT 73.9 hull -10 armour -0 by silt_boil
control start 2 LIFE HIT 80.5 hull -10 armour -0 by silt_boil
control start 2 LIFE HIT 86.5 hull -0 armour -0 by silt_boil
control start 2 LIFE END start 2 hull 100, dead at 86.5, first hit at 21.7, first machine within 25 m at -1.0, hits 11
control start 3 exit 0, script errors 0, the contact watch spoke 0 times
control start 3 LIFE HIT 32.2 hull -10 armour -0 by silt_boil
control start 3 LIFE HIT 37.5 hull -10 armour -0 by silt_boil
control start 3 LIFE HIT 43.4 hull -10 armour -0 by silt_boil
control start 3 LIFE HIT 50.0 hull -10 armour -0 by silt_boil
control start 3 LIFE HIT 53.6 hull -10 armour -0 by hooker
control start 3 LIFE HIT 54.7 hull -10 armour -0 by chaser
control start 3 LIFE HIT 56.3 hull -8 armour -2 by chaser
control start 3 LIFE HIT 71.3 hull -5 armour -5 by silt_boil
control start 3 LIFE HIT 78.2 hull -5 armour -5 by silt_boil
control start 3 LIFE HIT 83.6 hull -8 armour -2 by silt_boil
control start 3 LIFE HIT 89.4 hull -10 armour -0 by silt_boil
control start 3 LIFE HIT 95.9 hull -4 armour -0 by silt_boil
control start 3 LIFE END start 3 hull 100, dead at 95.9, first hit at 32.2, first machine within 25 m at 31.6, hits 12
control start 4 exit 0, script errors 0, the contact watch spoke 0 times
control start 4 LIFE HIT 46.2 hull -10 armour -0 by silt_boil
control start 4 LIFE HIT 53.2 hull -10 armour -0 by silt_boil
control start 4 LIFE HIT 59.7 hull -10 armour -0 by silt_boil
control start 4 LIFE HIT 66.7 hull -10 armour -0 by silt_boil
control start 4 LIFE HIT 73.4 hull -10 armour -0 by silt_boil
control start 4 LIFE HIT 79.9 hull -10 armour -0 by silt_boil
control start 4 LIFE HIT 85.3 hull -10 armour -0 by silt_boil
control start 4 LIFE HIT 92.5 hull -10 armour -0 by silt_boil
control start 4 LIFE HIT 97.9 hull -10 armour -0 by silt_boil
control start 4 LIFE HIT 103.4 hull -10 armour -0 by silt_boil
control start 4 LIFE HIT 109.2 hull -0 armour -0 by silt_boil
control start 4 LIFE END start 4 hull 100, dead at 109.2, first hit at 46.2, first machine within 25 m at -1.0, hits 11
control start 1 exit 0, script errors 0, the contact watch spoke 0 times
control start 1 LIFE HIT 47.2 hull -10 armour -0 by silt_boil
control start 1 LIFE HIT 53.0 hull -10 armour -0 by silt_boil
control start 1 LIFE HIT 60.1 hull -10 armour -0 by silt_boil
control start 1 LIFE HIT 65.6 hull -10 armour -0 by silt_boil
control start 1 LIFE HIT 71.3 hull -10 armour -0 by silt_boil
control start 1 LIFE HIT 78.0 hull -10 armour -0 by silt_boil
control start 1 LIFE HIT 85.1 hull -10 armour -0 by silt_boil
control start 1 LIFE HIT 90.6 hull -10 armour -0 by silt_boil
control start 1 LIFE HIT 97.6 hull -10 armour -0 by silt_boil
control start 1 LIFE HIT 104.3 hull -10 armour -0 by silt_boil
control start 1 LIFE HIT 109.6 hull -0 armour -0 by silt_boil
control start 1 LIFE END start 1 hull 100, dead at 109.6, first hit at 47.2, first machine within 25 m at 53.8, hits 11
control start 5 exit 0, script errors 0, the contact watch spoke 0 times
control start 5 LIFE HIT 47.2 hull -10 armour -0 by silt_boil
control start 5 LIFE HIT 54.4 hull -10 armour -0 by silt_boil
control start 5 LIFE HIT 60.3 hull -10 armour -0 by silt_boil
control start 5 LIFE HIT 65.5 hull -10 armour -0 by silt_boil
control start 5 LIFE HIT 72.6 hull -10 armour -0 by silt_boil
control start 5 LIFE HIT 78.1 hull -10 armour -0 by silt_boil
control start 5 LIFE HIT 84.5 hull -10 armour -0 by silt_boil
control start 5 LIFE HIT 91.3 hull -10 armour -0 by silt_boil
control start 5 LIFE HIT 97.0 hull -10 armour -0 by silt_boil
control start 5 LIFE HIT 103.5 hull -10 armour -0 by silt_boil
control start 5 LIFE HIT 110.4 hull -0 armour -0 by silt_boil
control start 5 LIFE END start 5 hull 100, dead at 110.4, first hit at 47.2, first machine within 25 m at -1.0, hits 11
control start 6 exit 0, script errors 0, the contact watch spoke 0 times
control start 6 LIFE HIT 37.4 hull -10 armour -0 by silt_boil
control start 6 LIFE HIT 44.3 hull -10 armour -0 by silt_boil
control start 6 LIFE HIT 50.3 hull -10 armour -0 by silt_boil
control start 6 LIFE HIT 57.4 hull -10 armour -0 by silt_boil
control start 6 LIFE HIT 63.4 hull -10 armour -0 by silt_boil
control start 6 LIFE HIT 68.6 hull -10 armour -0 by silt_boil
control start 6 LIFE HIT 74.9 hull -10 armour -0 by silt_boil
control start 6 LIFE HIT 81.1 hull -10 armour -0 by silt_boil
control start 6 LIFE HIT 87.6 hull -10 armour -0 by silt_boil
control start 6 LIFE HIT 93.9 hull -10 armour -0 by silt_boil
control start 6 LIFE HIT 100.2 hull -0 armour -0 by silt_boil
control start 6 LIFE END start 6 hull 100, dead at 100.2, first hit at 37.4, first machine within 25 m at 42.8, hits 11
control yard 3 exit 0, script errors 0, the contact watch spoke 0 times
control yard 3 LIFE HIT 1.8 hull -10 armour -0 by chaser
control yard 3 LIFE HIT 5.7 hull -8 armour -2 by lobber
control yard 3 LIFE HIT 6.8 hull -10 armour -0 by chaser
control yard 3 LIFE HIT 11.2 hull -7 armour -3 by chaser
control yard 3 LIFE HIT 16.5 hull -6 armour -4 by lobber
control yard 3 LIFE HIT 20.1 hull -10 armour -0 by lobber
control yard 3 LIFE HIT 23.7 hull -10 armour -0 by lobber
control yard 3 LIFE HIT 27.3 hull -10 armour -0 by lobber
control yard 3 LIFE HIT 31.0 hull -10 armour -0 by lobber
control yard 3 LIFE HIT 34.6 hull -10 armour -0 by lobber
control yard 3 LIFE HIT 38.2 hull -8 armour -0 by lobber
control yard 3 LIFE END yard 3 hull 100, dead at 38.2, first hit at 1.8, first machine within 25 m at 0.0, hits 11
control yard 1 exit 0, script errors 0, the contact watch spoke 0 times
control yard 1 LIFE HIT 1.8 hull -10 armour -0 by chaser
control yard 1 LIFE HIT 5.7 hull -8 armour -2 by lobber
control yard 1 LIFE HIT 6.3 hull -10 armour -0 by chaser
control yard 1 LIFE HIT 10.6 hull -7 armour -3 by chaser
control yard 1 LIFE END yard 1 hull 100, dead at -1.0, first hit at 1.8, first machine within 25 m at 0.0, hits 4
control yard 4 exit 0, script errors 0, the contact watch spoke 0 times
control yard 4 LIFE HIT 1.8 hull -10 armour -0 by chaser
control yard 4 LIFE HIT 5.7 hull -8 armour -2 by lobber
control yard 4 LIFE HIT 6.3 hull -10 armour -0 by chaser
control yard 4 LIFE HIT 12.9 hull -7 armour -3 by lobber
control yard 4 LIFE HIT 13.5 hull -10 armour -0 by chaser
control yard 4 LIFE HIT 20.1 hull -6 armour -4 by lobber
control yard 4 LIFE HIT 23.7 hull -10 armour -0 by lobber
control yard 4 LIFE HIT 27.3 hull -10 armour -0 by lobber
control yard 4 LIFE HIT 31.0 hull -10 armour -0 by lobber
control yard 4 LIFE HIT 34.6 hull -10 armour -0 by lobber
control yard 4 LIFE HIT 38.2 hull -8 armour -0 by lobber
control yard 4 LIFE END yard 4 hull 100, dead at 38.2, first hit at 1.8, first machine within 25 m at 0.0, hits 11
control yard 2 exit 0, script errors 0, the contact watch spoke 0 times
control yard 2 LIFE HIT 1.8 hull -10 armour -0 by chaser
control yard 2 LIFE HIT 5.7 hull -8 armour -2 by lobber
control yard 2 LIFE HIT 6.3 hull -10 armour -0 by chaser
control yard 2 LIFE HIT 10.6 hull -7 armour -3 by chaser
control yard 2 LIFE END yard 2 hull 100, dead at -1.0, first hit at 1.8, first machine within 25 m at 0.0, hits 4
control idle 1 exit 0, script errors 0, the contact watch spoke 0 times
control idle 2 exit 0, script errors 0, the contact watch spoke 0 times
control idle 3 exit 0, script errors 0, the contact watch spoke 0 times
control idle 4 exit 0, script errors 0, the contact watch spoke 0 times
control idle 5 exit 0, script errors 0, the contact watch spoke 0 times
control idle 6 exit 0, script errors 0, the contact watch spoke 0 times
control yard 5 exit 0, script errors 0, the contact watch spoke 0 times
control yard 5 LIFE HIT 1.8 hull -10 armour -0 by chaser
control yard 5 LIFE HIT 5.7 hull -8 armour -2 by lobber
control yard 5 LIFE HIT 6.3 hull -10 armour -0 by chaser
control yard 5 LIFE HIT 10.7 hull -7 armour -3 by chaser
control yard 5 LIFE END yard 5 hull 100, dead at -1.0, first hit at 1.8, first machine within 25 m at 0.0, hits 4
control yard 6 exit 0, script errors 0, the contact watch spoke 0 times
control yard 6 LIFE HIT 1.8 hull -10 armour -0 by chaser
control yard 6 LIFE HIT 5.7 hull -8 armour -2 by lobber
control yard 6 LIFE HIT 6.5 hull -10 armour -0 by chaser
control yard 6 LIFE HIT 10.9 hull -7 armour -3 by chaser
control yard 6 LIFE END yard 6 hull 100, dead at -1.0, first hit at 1.8, first machine within 25 m at 0.0, hits 4
control firing 1 exit 0, script errors 0, the contact watch spoke 0 times
control firing 2 exit 0, script errors 0, the contact watch spoke 0 times
control firing 3 exit 0, script errors 0, the contact watch spoke 0 times
control firing 4 exit 0, script errors 0, the contact watch spoke 0 times
control firing 5 exit 0, script errors 0, the contact watch spoke 0 times
control firing 6 exit 0, script errors 0, the contact watch spoke 0 times
control firing 1 {'beaten': 4, 'hits': 1, 'shots': 91, 'damage': 164, 'farthest m': 21.7, 'machine under it': 0, 'fastest up m/s': 1.7} 
control firing 2 {'beaten': 4, 'hits': 0, 'shots': 90, 'damage': 144, 'farthest m': 0.0, 'machine under it': 0, 'fastest up m/s': 0.0} 
control firing 3 {'beaten': 4, 'hits': 0, 'shots': 90, 'damage': 144, 'farthest m': 0.0, 'machine under it': 0, 'fastest up m/s': 0.0} 
control firing 4 {'beaten': 4, 'hits': 0, 'shots': 90, 'damage': 149, 'farthest m': 0.0, 'machine under it': 0, 'fastest up m/s': 0.0} 
control firing 5 {'beaten': 4, 'hits': 0, 'shots': 90, 'damage': 144, 'farthest m': 0.0, 'machine under it': 0, 'fastest up m/s': 0.0} 
control firing 6 {'beaten': 4, 'hits': 0, 'shots': 90, 'damage': 144, 'farthest m': 0.0, 'machine under it': 0, 'fastest up m/s': 0.0} 
control idle 1 {'beaten': 3, 'hits': 4, 'shots': 0, 'damage': 144, 'farthest m': 66.5, 'machine under it': 0, 'fastest up m/s': 1.0} 
control idle 2 {'beaten': 3, 'hits': 4, 'shots': 0, 'damage': 144, 'farthest m': 66.6, 'machine under it': 0, 'fastest up m/s': 1.6} 
control idle 3 {'beaten': 3, 'hits': 9, 'shots': 0, 'damage': 144, 'farthest m': 54.9, 'machine under it': 0, 'fastest up m/s': 1.9} 
control idle 4 {'beaten': 3, 'hits': 9, 'shots': 0, 'damage': 144, 'farthest m': 71.3, 'machine under it': 0, 'fastest up m/s': 14.3} 
control idle 5 {'beaten': 3, 'hits': 4, 'shots': 0, 'damage': 144, 'farthest m': 70.0, 'machine under it': 0, 'fastest up m/s': 1.4} 
control idle 6 {'beaten': 3, 'hits': 4, 'shots': 0, 'damage': 144, 'farthest m': 65.9, 'machine under it': 0, 'fastest up m/s': 0.8} 
mine firing 1 {'beaten': 4, 'hits': 6, 'shots': 90, 'damage': 164, 'farthest m': 10.1, 'machine under it': 0, 'fastest up m/s': 2.7} 
mine firing 2 {'beaten': 4, 'hits': 0, 'shots': 90, 'damage': 144, 'farthest m': 0.0, 'machine under it': 0, 'fastest up m/s': 0.0} 
mine firing 3 {'beaten': 4, 'hits': 0, 'shots': 90, 'damage': 144, 'farthest m': 0.0, 'machine under it': 0, 'fastest up m/s': 0.0} 
mine firing 4 {'beaten': 4, 'hits': 0, 'shots': 90, 'damage': 149, 'farthest m': 0.0, 'machine under it': 0, 'fastest up m/s': 0.0} 
mine firing 5 {'beaten': 4, 'hits': 0, 'shots': 90, 'damage': 144, 'farthest m': 0.0, 'machine under it': 0, 'fastest up m/s': 0.0} 
mine firing 6 {'beaten': 4, 'hits': 0, 'shots': 90, 'damage': 144, 'farthest m': 0.0, 'machine under it': 0, 'fastest up m/s': 0.0} 
mine idle 1 {'beaten': 0, 'hits': 22, 'shots': 0, 'damage': 0, 'farthest m': 15.8, 'machine under it': 0, 'fastest up m/s': 2.7} 
mine idle 2 {'beaten': 0, 'hits': 21, 'shots': 0, 'damage': 0, 'farthest m': 11.1, 'machine under it': 0, 'fastest up m/s': 2.7} 
mine idle 3 {'beaten': 0, 'hits': 21, 'shots': 0, 'damage': 0, 'farthest m': 11.6, 'machine under it': 0, 'fastest up m/s': 2.7} 
mine idle 4 {'beaten': 0, 'hits': 22, 'shots': 0, 'damage': 0, 'farthest m': 11.5, 'machine under it': 0, 'fastest up m/s': 2.7} 
mine idle 5 {'beaten': 0, 'hits': 18, 'shots': 0, 'damage': 0, 'farthest m': 7.8, 'machine under it': 0, 'fastest up m/s': 2.7} 
mine idle 6 {'beaten': 0, 'hits': 22, 'shots': 0, 'damage': 0, 'farthest m': 16.1, 'machine under it': 0, 'fastest up m/s': 2.7} 
MEAN firing control n=6 beaten 4.0 (4 to 4), hits 0.2 (0 to 1), shots 90.2 (90 to 91), damage 148.2 (144 to 164), farthest m 3.6 (0 to 21.7), machine under it 0.0 (0 to 0), fastest up m/s 0.3 (0 to 1.7)
MEAN firing mine n=6 beaten 4.0 (4 to 4), hits 1.0 (0 to 6), shots 90.0 (90 to 90), damage 148.2 (144 to 164), farthest m 1.7 (0 to 10.1), machine under it 0.0 (0 to 0), fastest up m/s 0.5 (0 to 2.7)
MEAN idle control n=6 beaten 3.0 (3 to 3), hits 5.7 (4 to 9), shots 0.0 (0 to 0), damage 144.0 (144 to 144), farthest m 65.9 (54.9 to 71.3), machine under it 0.0 (0 to 0), fastest up m/s 3.5 (0.8 to 14.3)
MEAN idle mine n=6 beaten 0.0 (0 to 0), hits 21.0 (18 to 22), shots 0.0 (0 to 0), damage 0.0 (0 to 0), farthest m 12.3 (7.8 to 16.1), machine under it 0.0 (0 to 0), fastest up m/s 2.7 (2.7 to 2.7)
```

## All LIFE lines of the start logs
```
control-start1.log:LIFE start 1 begins with hull 100 of 100, state 2, stage park_dam
control-start1.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
control-start1.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
control-start1.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
control-start1.log:LIFE ARRIVES 22.9 lobber pack 0 at 74 m
control-start1.log:LIFE ARRIVES 22.9 ramp_flipper pack 0 at 61 m
control-start1.log:LIFE ARRIVES 22.9 chaser pack 0 at 65 m
control-start1.log:LIFE ARRIVES 46.0 hooker pack 1 at 39 m
control-start1.log:LIFE ARRIVES 50.4 hooker pack 2 at 61 m
control-start1.log:LIFE ARRIVES 50.4 chaser pack 2 at 60 m
control-start1.log:LIFE ARRIVES 50.4 chaser pack 2 at 55 m
control-start1.log:LIFE ARRIVES 82.9 plated_brute pack 3 at 61 m
control-start1.log:LIFE ARRIVES 82.9 hooker pack 3 at 60 m
control-start1.log:LIFE ARRIVES 91.0 ramp_flipper pack 4 at 39 m
control-start1.log:LIFE HIT 47.2 hull -10 armour -0 by silt_boil
control-start1.log:LIFE HIT 53.0 hull -10 armour -0 by silt_boil
control-start1.log:LIFE HIT 60.1 hull -10 armour -0 by silt_boil
control-start1.log:LIFE HIT 65.6 hull -10 armour -0 by silt_boil
control-start1.log:LIFE HIT 71.3 hull -10 armour -0 by silt_boil
control-start1.log:LIFE HIT 78.0 hull -10 armour -0 by silt_boil
control-start1.log:LIFE HIT 85.1 hull -10 armour -0 by silt_boil
control-start1.log:LIFE HIT 90.6 hull -10 armour -0 by silt_boil
control-start1.log:LIFE HIT 97.6 hull -10 armour -0 by silt_boil
control-start1.log:LIFE HIT 104.3 hull -10 armour -0 by silt_boil
control-start1.log:LIFE HIT 109.6 hull -0 armour -0 by silt_boil
control-start1.log:LIFE END start 1 hull 100, dead at 109.6, first hit at 47.2, first machine within 25 m at 53.8, hits 11
control-start2.log:LIFE start 2 begins with hull 100 of 100, state 2, stage park_dam
control-start2.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
control-start2.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
control-start2.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
control-start2.log:LIFE ARRIVES 17.0 boom_tender pack 0 at 57 m
control-start2.log:LIFE ARRIVES 17.0 chaser pack 0 at 59 m
control-start2.log:LIFE ARRIVES 17.0 chaser pack 0 at 59 m
control-start2.log:LIFE ARRIVES 46.0 hooker pack 1 at 39 m
control-start2.log:LIFE ARRIVES 64.7 lobber pack 2 at 72 m
control-start2.log:LIFE ARRIVES 64.7 chaser pack 2 at 62 m
control-start2.log:LIFE ARRIVES 64.7 chaser pack 2 at 62 m
control-start2.log:LIFE ARRIVES 64.7 chaser pack 2 at 64 m
control-start2.log:LIFE HIT 21.7 hull -10 armour -0 by silt_boil
control-start2.log:LIFE HIT 27.7 hull -10 armour -0 by silt_boil
control-start2.log:LIFE HIT 34.4 hull -10 armour -0 by silt_boil
control-start2.log:LIFE HIT 40.2 hull -10 armour -0 by silt_boil
control-start2.log:LIFE HIT 47.0 hull -10 armour -0 by silt_boil
control-start2.log:LIFE HIT 53.9 hull -10 armour -0 by silt_boil
control-start2.log:LIFE HIT 60.7 hull -10 armour -0 by silt_boil
control-start2.log:LIFE HIT 67.1 hull -10 armour -0 by silt_boil
control-start2.log:LIFE HIT 73.9 hull -10 armour -0 by silt_boil
control-start2.log:LIFE HIT 80.5 hull -10 armour -0 by silt_boil
control-start2.log:LIFE HIT 86.5 hull -0 armour -0 by silt_boil
control-start2.log:LIFE END start 2 hull 100, dead at 86.5, first hit at 21.7, first machine within 25 m at -1.0, hits 11
control-start3.log:LIFE start 3 begins with hull 100 of 100, state 2, stage park_dam
control-start3.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
control-start3.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
control-start3.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
control-start3.log:LIFE ARRIVES 28.6 hooker pack 0 at 52 m
control-start3.log:LIFE ARRIVES 28.6 chaser pack 0 at 55 m
control-start3.log:LIFE ARRIVES 28.6 chaser pack 0 at 56 m
control-start3.log:LIFE ARRIVES 46.0 hooker pack 1 at 39 m
control-start3.log:LIFE ARRIVES 50.4 mag_trapper pack 2 at 64 m
control-start3.log:LIFE ARRIVES 50.4 chaser pack 2 at 56 m
control-start3.log:LIFE ARRIVES 50.4 chaser pack 2 at 58 m
control-start3.log:LIFE ARRIVES 64.4 plated_brute pack 3 at 92 m
control-start3.log:LIFE ARRIVES 64.7 hooker pack 4 at 68 m
control-start3.log:LIFE ARRIVES 64.7 chaser pack 4 at 70 m
control-start3.log:LIFE ARRIVES 64.7 chaser pack 4 at 71 m
control-start3.log:LIFE ARRIVES 91.0 ramp_flipper pack 5 at 34 m
control-start3.log:LIFE ARRIVES 91.6 chaser pack 6 at 99 m
control-start3.log:LIFE ARRIVES 91.7 chaser pack 6 at 100 m
control-start3.log:LIFE ARRIVES 93.8 mag_trapper pack 6 at 100 m
control-start3.log:LIFE HIT 32.2 hull -10 armour -0 by silt_boil
control-start3.log:LIFE HIT 37.5 hull -10 armour -0 by silt_boil
control-start3.log:LIFE HIT 43.4 hull -10 armour -0 by silt_boil
control-start3.log:LIFE HIT 50.0 hull -10 armour -0 by silt_boil
control-start3.log:LIFE HIT 53.6 hull -10 armour -0 by hooker
control-start3.log:LIFE HIT 54.7 hull -10 armour -0 by chaser
control-start3.log:LIFE HIT 56.3 hull -8 armour -2 by chaser
control-start3.log:LIFE HIT 71.3 hull -5 armour -5 by silt_boil
control-start3.log:LIFE HIT 78.2 hull -5 armour -5 by silt_boil
control-start3.log:LIFE HIT 83.6 hull -8 armour -2 by silt_boil
control-start3.log:LIFE HIT 89.4 hull -10 armour -0 by silt_boil
control-start3.log:LIFE HIT 95.9 hull -4 armour -0 by silt_boil
control-start3.log:LIFE END start 3 hull 100, dead at 95.9, first hit at 32.2, first machine within 25 m at 31.6, hits 12
control-start4.log:LIFE start 4 begins with hull 100 of 100, state 2, stage park_dam
control-start4.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
control-start4.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
control-start4.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
control-start4.log:LIFE ARRIVES 39.7 lobber pack 0 at 78 m
control-start4.log:LIFE ARRIVES 39.7 chaser pack 0 at 72 m
control-start4.log:LIFE ARRIVES 39.7 chaser pack 0 at 70 m
control-start4.log:LIFE ARRIVES 39.7 chaser pack 0 at 71 m
control-start4.log:LIFE ARRIVES 46.0 hooker pack 1 at 39 m
control-start4.log:LIFE ARRIVES 60.0 hooker pack 2 at 48 m
control-start4.log:LIFE ARRIVES 60.0 chaser pack 2 at 52 m
control-start4.log:LIFE ARRIVES 87.3 plated_brute pack 3 at 45 m
control-start4.log:LIFE ARRIVES 87.3 hooker pack 3 at 45 m
control-start4.log:LIFE ARRIVES 87.3 boom_tender pack 3 at 45 m
control-start4.log:LIFE ARRIVES 91.0 ramp_flipper pack 4 at 38 m
control-start4.log:LIFE HIT 46.2 hull -10 armour -0 by silt_boil
control-start4.log:LIFE HIT 53.2 hull -10 armour -0 by silt_boil
control-start4.log:LIFE HIT 59.7 hull -10 armour -0 by silt_boil
control-start4.log:LIFE HIT 66.7 hull -10 armour -0 by silt_boil
control-start4.log:LIFE HIT 73.4 hull -10 armour -0 by silt_boil
control-start4.log:LIFE HIT 79.9 hull -10 armour -0 by silt_boil
control-start4.log:LIFE HIT 85.3 hull -10 armour -0 by silt_boil
control-start4.log:LIFE HIT 92.5 hull -10 armour -0 by silt_boil
control-start4.log:LIFE HIT 97.9 hull -10 armour -0 by silt_boil
control-start4.log:LIFE HIT 103.4 hull -10 armour -0 by silt_boil
control-start4.log:LIFE HIT 109.2 hull -0 armour -0 by silt_boil
control-start4.log:LIFE END start 4 hull 100, dead at 109.2, first hit at 46.2, first machine within 25 m at -1.0, hits 11
control-start5.log:LIFE start 5 begins with hull 100 of 100, state 2, stage park_dam
control-start5.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
control-start5.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
control-start5.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
control-start5.log:LIFE ARRIVES 45.1 hooker pack 0 at 53 m
control-start5.log:LIFE ARRIVES 45.1 chaser pack 0 at 54 m
control-start5.log:LIFE ARRIVES 45.1 chaser pack 0 at 55 m
control-start5.log:LIFE ARRIVES 46.0 hooker pack 1 at 39 m
control-start5.log:LIFE ARRIVES 60.0 lobber pack 2 at 68 m
control-start5.log:LIFE ARRIVES 60.0 ramp_flipper pack 2 at 60 m
control-start5.log:LIFE ARRIVES 60.0 chaser pack 2 at 63 m
control-start5.log:LIFE ARRIVES 82.9 plated_brute pack 3 at 58 m
control-start5.log:LIFE ARRIVES 82.9 hooker pack 3 at 56 m
control-start5.log:LIFE ARRIVES 82.9 boom_tender pack 3 at 57 m
control-start5.log:LIFE ARRIVES 91.0 ramp_flipper pack 4 at 38 m
control-start5.log:LIFE HIT 47.2 hull -10 armour -0 by silt_boil
control-start5.log:LIFE HIT 54.4 hull -10 armour -0 by silt_boil
control-start5.log:LIFE HIT 60.3 hull -10 armour -0 by silt_boil
control-start5.log:LIFE HIT 65.5 hull -10 armour -0 by silt_boil
control-start5.log:LIFE HIT 72.6 hull -10 armour -0 by silt_boil
control-start5.log:LIFE HIT 78.1 hull -10 armour -0 by silt_boil
control-start5.log:LIFE HIT 84.5 hull -10 armour -0 by silt_boil
control-start5.log:LIFE HIT 91.3 hull -10 armour -0 by silt_boil
control-start5.log:LIFE HIT 97.0 hull -10 armour -0 by silt_boil
control-start5.log:LIFE HIT 103.5 hull -10 armour -0 by silt_boil
control-start5.log:LIFE HIT 110.4 hull -0 armour -0 by silt_boil
control-start5.log:LIFE END start 5 hull 100, dead at 110.4, first hit at 47.2, first machine within 25 m at -1.0, hits 11
control-start6.log:LIFE start 6 begins with hull 100 of 100, state 2, stage park_dam
control-start6.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
control-start6.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
control-start6.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
control-start6.log:LIFE ARRIVES 28.6 lobber pack 0 at 72 m
control-start6.log:LIFE ARRIVES 28.6 ramp_flipper pack 0 at 61 m
control-start6.log:LIFE ARRIVES 39.7 boom_tender pack 1 at 50 m
control-start6.log:LIFE ARRIVES 39.7 chaser pack 1 at 60 m
control-start6.log:LIFE ARRIVES 39.7 chaser pack 1 at 57 m
control-start6.log:LIFE ARRIVES 46.0 hooker pack 2 at 39 m
control-start6.log:LIFE ARRIVES 91.0 ramp_flipper pack 3 at 38 m
control-start6.log:LIFE ARRIVES 99.5 plated_brute pack 4 at 56 m
control-start6.log:LIFE ARRIVES 99.5 hooker pack 4 at 57 m
control-start6.log:LIFE ARRIVES 99.5 boom_tender pack 4 at 57 m
control-start6.log:LIFE HIT 37.4 hull -10 armour -0 by silt_boil
control-start6.log:LIFE HIT 44.3 hull -10 armour -0 by silt_boil
control-start6.log:LIFE HIT 50.3 hull -10 armour -0 by silt_boil
control-start6.log:LIFE HIT 57.4 hull -10 armour -0 by silt_boil
control-start6.log:LIFE HIT 63.4 hull -10 armour -0 by silt_boil
control-start6.log:LIFE HIT 68.6 hull -10 armour -0 by silt_boil
control-start6.log:LIFE HIT 74.9 hull -10 armour -0 by silt_boil
control-start6.log:LIFE HIT 81.1 hull -10 armour -0 by silt_boil
control-start6.log:LIFE HIT 87.6 hull -10 armour -0 by silt_boil
control-start6.log:LIFE HIT 93.9 hull -10 armour -0 by silt_boil
control-start6.log:LIFE HIT 100.2 hull -0 armour -0 by silt_boil
control-start6.log:LIFE END start 6 hull 100, dead at 100.2, first hit at 37.4, first machine within 25 m at 42.8, hits 11
mine-start1.log:LIFE start 1 begins with hull 100 of 100, state 2, stage park_dam
mine-start1.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
mine-start1.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
mine-start1.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
mine-start1.log:LIFE ARRIVES 22.9 lobber pack 0 at 74 m
mine-start1.log:LIFE ARRIVES 22.9 ramp_flipper pack 0 at 61 m
mine-start1.log:LIFE ARRIVES 22.9 chaser pack 0 at 65 m
mine-start1.log:LIFE ARRIVES 46.0 hooker pack 1 at 39 m
mine-start1.log:LIFE ARRIVES 50.4 hooker pack 2 at 61 m
mine-start1.log:LIFE ARRIVES 50.4 chaser pack 2 at 60 m
mine-start1.log:LIFE ARRIVES 50.4 chaser pack 2 at 55 m
mine-start1.log:LIFE HIT 47.2 hull -10 armour -0 by silt_boil
mine-start1.log:LIFE HIT 53.0 hull -10 armour -0 by silt_boil
mine-start1.log:LIFE HIT 58.7 hull -10 armour -0 by chaser
mine-start1.log:LIFE HIT 60.1 hull -10 armour -0 by silt_boil
mine-start1.log:LIFE HIT 61.5 hull -10 armour -0 by chaser
mine-start1.log:LIFE HIT 62.7 hull -10 armour -0 by chaser
mine-start1.log:LIFE HIT 63.8 hull -10 armour -0 by chaser
mine-start1.log:LIFE HIT 64.9 hull -10 armour -0 by chaser
mine-start1.log:LIFE HIT 65.6 hull -10 armour -0 by silt_boil
mine-start1.log:LIFE HIT 66.8 hull -10 armour -0 by chaser
mine-start1.log:LIFE HIT 68.2 hull -0 armour -0 by chaser
mine-start1.log:LIFE END start 1 hull 100, dead at 68.2, first hit at 47.2, first machine within 25 m at 53.8, hits 11
mine-start2.log:LIFE start 2 begins with hull 100 of 100, state 2, stage park_dam
mine-start2.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
mine-start2.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
mine-start2.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
mine-start2.log:LIFE ARRIVES 17.0 boom_tender pack 0 at 57 m
mine-start2.log:LIFE ARRIVES 17.0 chaser pack 0 at 59 m
mine-start2.log:LIFE ARRIVES 17.0 chaser pack 0 at 59 m
mine-start2.log:LIFE ARRIVES 46.0 hooker pack 1 at 39 m
mine-start2.log:LIFE ARRIVES 64.7 lobber pack 2 at 72 m
mine-start2.log:LIFE ARRIVES 64.7 chaser pack 2 at 62 m
mine-start2.log:LIFE ARRIVES 64.7 chaser pack 2 at 62 m
mine-start2.log:LIFE ARRIVES 64.7 chaser pack 2 at 64 m
mine-start2.log:LIFE HIT 21.7 hull -10 armour -0 by silt_boil
mine-start2.log:LIFE HIT 27.7 hull -10 armour -0 by silt_boil
mine-start2.log:LIFE HIT 34.4 hull -10 armour -0 by silt_boil
mine-start2.log:LIFE HIT 40.2 hull -10 armour -0 by silt_boil
mine-start2.log:LIFE HIT 47.0 hull -10 armour -0 by silt_boil
mine-start2.log:LIFE HIT 53.9 hull -10 armour -0 by silt_boil
mine-start2.log:LIFE HIT 60.7 hull -10 armour -0 by silt_boil
mine-start2.log:LIFE HIT 67.1 hull -10 armour -0 by silt_boil
mine-start2.log:LIFE HIT 73.9 hull -10 armour -0 by silt_boil
mine-start2.log:LIFE HIT 80.5 hull -10 armour -0 by silt_boil
mine-start2.log:LIFE HIT 82.6 hull -0 armour -0 by chaser
mine-start2.log:LIFE END start 2 hull 100, dead at 82.6, first hit at 21.7, first machine within 25 m at 79.3, hits 11
mine-start3.log:LIFE start 3 begins with hull 100 of 100, state 2, stage park_dam
mine-start3.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
mine-start3.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
mine-start3.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
mine-start3.log:LIFE ARRIVES 28.6 hooker pack 0 at 52 m
mine-start3.log:LIFE ARRIVES 28.6 chaser pack 0 at 55 m
mine-start3.log:LIFE ARRIVES 28.6 chaser pack 0 at 56 m
mine-start3.log:LIFE ARRIVES 45.1 mag_trapper pack 1 at 61 m
mine-start3.log:LIFE ARRIVES 45.1 chaser pack 1 at 56 m
mine-start3.log:LIFE ARRIVES 45.1 chaser pack 1 at 57 m
mine-start3.log:LIFE ARRIVES 46.0 hooker pack 2 at 38 m
mine-start3.log:LIFE HIT 32.2 hull -10 armour -0 by silt_boil
mine-start3.log:LIFE HIT 36.8 hull -10 armour -0 by chaser
mine-start3.log:LIFE HIT 37.5 hull -10 armour -0 by silt_boil
mine-start3.log:LIFE HIT 38.5 hull -10 armour -0 by chaser
mine-start3.log:LIFE HIT 40.1 hull -10 armour -0 by chaser
mine-start3.log:LIFE HIT 41.2 hull -10 armour -0 by chaser
mine-start3.log:LIFE HIT 42.4 hull -10 armour -0 by chaser
mine-start3.log:LIFE HIT 43.4 hull -10 armour -0 by silt_boil
mine-start3.log:LIFE HIT 45.8 hull -9 armour -1 by chaser
mine-start3.log:LIFE HIT 48.2 hull -9 armour -1 by chaser
mine-start3.log:LIFE HIT 50.0 hull -2 armour -0 by silt_boil
mine-start3.log:LIFE END start 3 hull 100, dead at 50.0, first hit at 32.2, first machine within 25 m at 31.6, hits 11
mine-start4.log:LIFE start 4 begins with hull 100 of 100, state 2, stage park_dam
mine-start4.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
mine-start4.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
mine-start4.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
mine-start4.log:LIFE ARRIVES 39.7 lobber pack 0 at 78 m
mine-start4.log:LIFE ARRIVES 39.7 chaser pack 0 at 72 m
mine-start4.log:LIFE ARRIVES 39.7 chaser pack 0 at 70 m
mine-start4.log:LIFE ARRIVES 39.7 chaser pack 0 at 71 m
mine-start4.log:LIFE ARRIVES 46.0 hooker pack 1 at 39 m
mine-start4.log:LIFE ARRIVES 60.0 hooker pack 2 at 48 m
mine-start4.log:LIFE ARRIVES 60.0 chaser pack 2 at 52 m
mine-start4.log:LIFE ARRIVES 87.3 plated_brute pack 3 at 45 m
mine-start4.log:LIFE ARRIVES 87.3 hooker pack 3 at 45 m
mine-start4.log:LIFE ARRIVES 87.3 boom_tender pack 3 at 45 m
mine-start4.log:LIFE ARRIVES 91.0 ramp_flipper pack 4 at 38 m
mine-start4.log:LIFE HIT 46.2 hull -10 armour -0 by silt_boil
mine-start4.log:LIFE HIT 53.2 hull -10 armour -0 by silt_boil
mine-start4.log:LIFE HIT 59.7 hull -10 armour -0 by silt_boil
mine-start4.log:LIFE HIT 66.7 hull -10 armour -0 by silt_boil
mine-start4.log:LIFE HIT 73.4 hull -10 armour -0 by silt_boil
mine-start4.log:LIFE HIT 79.9 hull -10 armour -0 by silt_boil
mine-start4.log:LIFE HIT 85.3 hull -10 armour -0 by silt_boil
mine-start4.log:LIFE HIT 92.5 hull -10 armour -0 by silt_boil
mine-start4.log:LIFE HIT 97.9 hull -10 armour -0 by silt_boil
mine-start4.log:LIFE HIT 103.4 hull -10 armour -0 by silt_boil
mine-start4.log:LIFE HIT 109.2 hull -0 armour -0 by silt_boil
mine-start4.log:LIFE END start 4 hull 100, dead at 109.2, first hit at 46.2, first machine within 25 m at -1.0, hits 11
mine-start5.log:LIFE start 5 begins with hull 100 of 100, state 2, stage park_dam
mine-start5.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
mine-start5.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
mine-start5.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
mine-start5.log:LIFE ARRIVES 45.1 hooker pack 0 at 53 m
mine-start5.log:LIFE ARRIVES 45.1 chaser pack 0 at 54 m
mine-start5.log:LIFE ARRIVES 45.1 chaser pack 0 at 55 m
mine-start5.log:LIFE ARRIVES 46.0 hooker pack 1 at 39 m
mine-start5.log:LIFE ARRIVES 60.0 lobber pack 2 at 68 m
mine-start5.log:LIFE ARRIVES 60.0 ramp_flipper pack 2 at 60 m
mine-start5.log:LIFE ARRIVES 60.0 chaser pack 2 at 63 m
mine-start5.log:LIFE HIT 47.2 hull -10 armour -0 by silt_boil
mine-start5.log:LIFE HIT 54.4 hull -10 armour -0 by silt_boil
mine-start5.log:LIFE HIT 60.3 hull -10 armour -0 by silt_boil
mine-start5.log:LIFE HIT 65.5 hull -10 armour -0 by silt_boil
mine-start5.log:LIFE HIT 66.7 hull -10 armour -0 by chaser
mine-start5.log:LIFE HIT 68.0 hull -10 armour -0 by chaser
mine-start5.log:LIFE HIT 69.1 hull -10 armour -0 by chaser
mine-start5.log:LIFE HIT 70.3 hull -10 armour -0 by chaser
mine-start5.log:LIFE HIT 71.4 hull -10 armour -0 by chaser
mine-start5.log:LIFE HIT 72.6 hull -10 armour -0 by silt_boil
mine-start5.log:LIFE HIT 75.0 hull -0 armour -0 by chaser
mine-start5.log:LIFE END start 5 hull 100, dead at 75.0, first hit at 47.2, first machine within 25 m at 62.3, hits 11
mine-start6.log:LIFE start 6 begins with hull 100 of 100, state 2, stage park_dam
mine-start6.log:LIFE ARRIVES 0.0 lobber pack -1 at 80 m
mine-start6.log:LIFE ARRIVES 0.0 lobber pack -1 at 87 m
mine-start6.log:LIFE ARRIVES 0.0 lobber pack -1 at 93 m
mine-start6.log:LIFE ARRIVES 28.6 lobber pack 0 at 72 m
mine-start6.log:LIFE ARRIVES 28.6 ramp_flipper pack 0 at 61 m
mine-start6.log:LIFE ARRIVES 39.7 boom_tender pack 1 at 50 m
mine-start6.log:LIFE ARRIVES 39.7 chaser pack 1 at 60 m
mine-start6.log:LIFE ARRIVES 39.7 chaser pack 1 at 57 m
mine-start6.log:LIFE ARRIVES 46.0 hooker pack 2 at 39 m
mine-start6.log:LIFE HIT 37.4 hull -10 armour -0 by silt_boil
mine-start6.log:LIFE HIT 44.3 hull -10 armour -0 by silt_boil
mine-start6.log:LIFE HIT 47.9 hull -10 armour -0 by chaser
mine-start6.log:LIFE HIT 49.0 hull -10 armour -0 by chaser
mine-start6.log:LIFE HIT 50.7 hull -10 armour -0 by chaser
mine-start6.log:LIFE HIT 51.7 hull -10 armour -0 by chaser
mine-start6.log:LIFE HIT 52.9 hull -10 armour -0 by chaser
mine-start6.log:LIFE HIT 54.5 hull -10 armour -0 by chaser
mine-start6.log:LIFE HIT 55.7 hull -10 armour -0 by chaser
mine-start6.log:LIFE HIT 56.9 hull -10 armour -0 by chaser
mine-start6.log:LIFE HIT 58.2 hull -0 armour -0 by chaser
mine-start6.log:LIFE END start 6 hull 100, dead at 58.2, first hit at 37.4, first machine within 25 m at 42.8, hits 11
```

## SCRIPT ERROR or "Solid contact" lines
None.
