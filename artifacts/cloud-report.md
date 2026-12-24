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
