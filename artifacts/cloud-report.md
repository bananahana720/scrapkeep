import not clean: `the second import was not clean (exit SIGABRT); no stamp written` (4,964 imported files; not repeated, no mark written).

# waking_contacts_test, "the foot turns a ball aside"

Base commit 692d7f6e50539b6ee4de82ff49e110a4495017d1 (origin/t3/waking-off-climb). Every run: `--fixed-fps 60` (the first five test lines name none), own `XDG_DATA_HOME`, three side by side, limit 900 s. The fast crowd library `horde_stepper` did not load (GLIBC_2.43 not found). No game code or test changed; only this report is committed.

## 1. This commit (692d7f6e)

- run 1: exit 1, 191 s, `waking_contacts_test: FAIL (1 of 65 checks)`, SCRIPT ERROR lines: 0
- run 2: exit 1, 187 s, `waking_contacts_test: FAIL (1 of 65 checks)`, SCRIPT ERROR lines: 0
- run 3: exit 1, 195 s, `waking_contacts_test: FAIL (1 of 65 checks)`, SCRIPT ERROR lines: 0

All FAIL and foot lines, the same text in runs 1, 2 and 3:

```
[the foot turns a ball aside at 6 m/s, -4 m off the middle] free true, slowest 1.62, at (13.62111, 1.0, 3.985382) -> PASS
[the foot turns a ball aside at 6 m/s, -1 m off the middle] free false, slowest 1.69, at (14.88436, 1.0, -3.048676) -> FAIL
[the foot turns a ball aside at 6 m/s, +1 m off the middle] free true, slowest 1.39, at (13.43785, 1.0, 4.584824) -> PASS
[the foot turns a ball aside at 6 m/s, +4 m off the middle] free true, slowest 5.09, at (28.86545, 1.0, -0.412033) -> PASS
[the foot turns a ball aside at 14 m/s, -4 m off the middle] free true, slowest 6.06, at (13.72234, 1.0, 3.600937) -> PASS
[the foot turns a ball aside at 14 m/s, -1 m off the middle] free true, slowest 7.03, at (13.40304, 0.999893, 4.616089) -> PASS
[the foot turns a ball aside at 14 m/s, +1 m off the middle] free true, slowest 7.72, at (13.43729, 1.0, 4.588348) -> PASS
[the foot turns a ball aside at 14 m/s, +4 m off the middle] free true, slowest 8.28, at (28.82908, 1.0, 0.151535) -> PASS
[the foot turns a ball aside at 24 m/s, -4 m off the middle] free true, slowest 11.12, at (13.78421, 1.454018, 3.049973) -> PASS
[the foot turns a ball aside at 24 m/s, -1 m off the middle] free true, slowest 13.16, at (13.35859, 1.010956, 4.573303) -> PASS
[the foot turns a ball aside at 24 m/s, +1 m off the middle] free true, slowest 14.62, at (13.32037, 1.0, 4.672943) -> PASS
[the foot turns a ball aside at 24 m/s, +4 m off the middle] free true, slowest 14.65, at (28.86526, 1.0, -0.041931) -> PASS
[the foot turns a ball aside at 36 m/s, -4 m off the middle] free true, slowest 12.66, at (13.86303, 1.531647, 2.992203) -> PASS
[the foot turns a ball aside at 36 m/s, -1 m off the middle] free true, slowest 17.46, at (13.44673, 1.133377, 4.529327) -> PASS
[the foot turns a ball aside at 36 m/s, +1 m off the middle] free true, slowest 22.17, at (13.395, 1.006065, 4.605576) -> PASS
[the foot turns a ball aside at 36 m/s, +4 m off the middle] free true, slowest 22.48, at (28.88564, 1.0, -1.090363) -> PASS
waking_contacts_test: FAIL (1 of 65 checks)
```

## 2. sketches/core-loop as 7c2a554f (origin/t3/waking-both)

- run 1: exit 0, 201 s, `waking_contacts_test: PASS (65 checks)`, SCRIPT ERROR lines: 0
- run 2: exit 0, 209 s, `waking_contacts_test: PASS (65 checks)`, SCRIPT ERROR lines: 0
- run 3: exit 0, 203 s, `waking_contacts_test: PASS (65 checks)`, SCRIPT ERROR lines: 0

All FAIL and foot lines, the same text in runs 1, 2 and 3:

```
[the foot turns a ball aside at 6 m/s, -4 m off the middle] free true, slowest 1.62, at (13.62111, 1.0, 3.985382) -> PASS
[the foot turns a ball aside at 6 m/s, -1 m off the middle] free true, slowest 1.48, at (13.43445, 1.0, 4.587784) -> PASS
[the foot turns a ball aside at 6 m/s, +1 m off the middle] free true, slowest 1.39, at (13.43829, 1.0, 4.584213) -> PASS
[the foot turns a ball aside at 6 m/s, +4 m off the middle] free true, slowest 1.85, at (28.80692, 1.0, 0.131149) -> PASS
[the foot turns a ball aside at 14 m/s, -4 m off the middle] free true, slowest 6.06, at (13.72233, 1.0, 3.600937) -> PASS
[the foot turns a ball aside at 14 m/s, -1 m off the middle] free true, slowest 7.03, at (13.40304, 0.999893, 4.616089) -> PASS
[the foot turns a ball aside at 14 m/s, +1 m off the middle] free true, slowest 7.72, at (13.4372, 1.0, 4.588394) -> PASS
[the foot turns a ball aside at 14 m/s, +4 m off the middle] free true, slowest 8.28, at (28.82907, 1.0, 0.151489) -> PASS
[the foot turns a ball aside at 24 m/s, -4 m off the middle] free true, slowest 11.12, at (13.78421, 1.454018, 3.049973) -> PASS
[the foot turns a ball aside at 24 m/s, -1 m off the middle] free true, slowest 13.16, at (13.3586, 1.010956, 4.573288) -> PASS
[the foot turns a ball aside at 24 m/s, +1 m off the middle] free true, slowest 14.62, at (13.32043, 1.0, 4.672897) -> PASS
[the foot turns a ball aside at 24 m/s, +4 m off the middle] free true, slowest 14.65, at (28.86526, 1.0, -0.041931) -> PASS
[the foot turns a ball aside at 36 m/s, -4 m off the middle] free true, slowest 12.66, at (13.86303, 1.531647, 2.992203) -> PASS
[the foot turns a ball aside at 36 m/s, -1 m off the middle] free true, slowest 17.46, at (13.44677, 1.133377, 4.529327) -> PASS
[the foot turns a ball aside at 36 m/s, +1 m off the middle] free true, slowest 22.17, at (13.395, 1.006065, 4.605576) -> PASS
[the foot turns a ball aside at 36 m/s, +4 m off the middle] free true, slowest 22.48, at (28.88564, 1.0, -1.090363) -> PASS
```

## 3. sketches/core-loop as a8ba5745 (origin/t3/safe-return)

- run 1: exit 1, 178 s, `waking_contacts_test: FAIL (1 of 65 checks)`, SCRIPT ERROR lines: 0
- run 2: exit 1, 184 s, `waking_contacts_test: FAIL (1 of 65 checks)`, SCRIPT ERROR lines: 0
- run 3: exit 1, 185 s, `waking_contacts_test: FAIL (1 of 65 checks)`, SCRIPT ERROR lines: 0

All FAIL and foot lines, the same text in runs 1, 2 and 3:

```
[the foot turns a ball aside at 6 m/s, -4 m off the middle] free true, slowest 1.62, at (13.62111, 1.0, 3.985382) -> PASS
[the foot turns a ball aside at 6 m/s, -1 m off the middle] free false, slowest 1.69, at (14.88436, 1.0, -3.048676) -> FAIL
[the foot turns a ball aside at 6 m/s, +1 m off the middle] free true, slowest 1.39, at (13.43785, 1.0, 4.584824) -> PASS
[the foot turns a ball aside at 6 m/s, +4 m off the middle] free true, slowest 5.09, at (28.86545, 1.0, -0.412033) -> PASS
[the foot turns a ball aside at 14 m/s, -4 m off the middle] free true, slowest 6.06, at (13.72234, 1.0, 3.600937) -> PASS
[the foot turns a ball aside at 14 m/s, -1 m off the middle] free true, slowest 7.03, at (13.40304, 0.999893, 4.616089) -> PASS
[the foot turns a ball aside at 14 m/s, +1 m off the middle] free true, slowest 7.72, at (13.43729, 1.0, 4.588348) -> PASS
[the foot turns a ball aside at 14 m/s, +4 m off the middle] free true, slowest 8.28, at (28.82908, 1.0, 0.151535) -> PASS
[the foot turns a ball aside at 24 m/s, -4 m off the middle] free true, slowest 11.12, at (13.78421, 1.454018, 3.049973) -> PASS
[the foot turns a ball aside at 24 m/s, -1 m off the middle] free true, slowest 13.16, at (13.35859, 1.010956, 4.573303) -> PASS
[the foot turns a ball aside at 24 m/s, +1 m off the middle] free true, slowest 14.62, at (13.32037, 1.0, 4.672943) -> PASS
[the foot turns a ball aside at 24 m/s, +4 m off the middle] free true, slowest 14.65, at (28.86526, 1.0, -0.041931) -> PASS
[the foot turns a ball aside at 36 m/s, -4 m off the middle] free true, slowest 12.66, at (13.86303, 1.531647, 2.992203) -> PASS
[the foot turns a ball aside at 36 m/s, -1 m off the middle] free true, slowest 17.46, at (13.44673, 1.133377, 4.529327) -> PASS
[the foot turns a ball aside at 36 m/s, +1 m off the middle] free true, slowest 22.17, at (13.395, 1.006065, 4.605576) -> PASS
[the foot turns a ball aside at 36 m/s, +4 m off the middle] free true, slowest 22.48, at (28.88564, 1.0, -1.090363) -> PASS
waking_contacts_test: FAIL (1 of 65 checks)
```

## 4. The red roll on this commit, second by second

Own script in `artifacts/local` (not committed): it extends the test, runs the same earlier steps, then the same -4 m and -1 m rolls at 6 m/s, and logs the -1 m one. It ran twice, with the same places and speeds; both ended at the test's own (14.884, 1.000, -3.049). Place is relative to the arena middle, as in the test. Start (from (15.287, -13.659) to (19.753, 5.484)). The contacts in the start row are from before the first step at the new place.

Bodies:

- A = `@Node3D@2/@StaticBody3D@10031`, under `src/game.gd`: a cylinder r 36, h 2, and a concave mesh of 2400 faces, 72 x 7 x 72.
- B = `@Node3D@2/Flow/WakingBoss/@Node3D@10110/@StaticBody3D@10341`, under `src/presentation/arena_waking_sieve.gd`: one concave mesh of 960 faces, box from (-26.0, 0.0, -28.0), size 54.0 x 16.7 x 60.2.

| time | place (x, y, z) | speed m/s | velocity | touching now | touched in that second |
|---|---|---|---|---|---|
| start | (15.287, 1.000, -13.659) | 6.000 | (1.363, 0.000, 5.843) | A | - |
| 1.00 s | (16.564, 1.000, -8.183) | 5.386 | (1.224, -0.000, 5.245) | A | A |
| 2.00 s | (17.721, 1.000, -3.226) | 4.808 | (1.092, 0.000, 4.682) | A | A |
| 3.00 s | (17.189, 1.000, -0.010) | 2.736 | (-1.294, 0.000, 2.411) | A | A+B |
| 4.00 s | (15.915, 1.000, 2.119) | 2.205 | (-1.368, -0.000, 1.730) | A+B | A+B |
| 5.00 s | (14.577, 1.000, 3.602) | 1.806 | (-1.313, -0.000, 1.240) | A+B | A+B |
| 6.00 s | (14.458, 1.000, 1.845) | 2.545 | (0.221, -0.000, -2.535) | A | A+B |
| 7.00 s | (14.662, 1.000, -0.495) | 2.162 | (0.188, 0.000, -2.154) | A | A |
| 8.00 s | (14.834, 1.000, -2.468) | 1.806 | (0.157, -0.000, -1.800) | A | A |
| 8.33 s | (14.884, 1.000, -3.049) | 1.693 | (0.147, 0.000, -1.687) | A | A |

- end off -4: free true, slowest 1.62, at (13.62111, 1.0, 3.985382)
- end off -1: free false, slowest 1.69, at (14.88436, 1.0, -3.048676)

## Table

| state of sketches/core-loop | runs red / runs made |
|---|---|
| 692d7f6e (this commit, origin/t3/waking-off-climb) | 3 / 3 |
| 7c2a554f (origin/t3/waking-both) | 0 / 3 |
| a8ba5745 (origin/t3/safe-return) | 3 / 3 |
