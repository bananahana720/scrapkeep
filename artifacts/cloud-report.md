import not clean: `the second import was not clean (exit SIGABRT); no stamp written`. 4973 imported files are there; the import was not repeated.

# Island ram rows

**Planted runs that stayed green: none.** All 30 rows ran to a verdict: the 9 green rows exit 0, the 21 planted rows exit 1. No run hit the 1500 s limit (slowest 40 s).

Tested commit: `f6e57a11386d7d7904371479a8ef5d19c45b51b6`. No game or test file changed, so there is nothing new for a player or a builder. Headless, `--fixed-fps 120`, at most four at once.

Each plant failed the check the test header names for it. Some failed more:
- `--plant-any-way` also fails both "cut ... then a slow ball" checks, at all three rates.
- `--plant-wide-palm` also fails "some of them meet him and some pass him" at 90 Hz (the only rate with that check).
- `--plant-high` also fails "the blow falls when the ball touches the drawn hand" (no ball met him, so that check cannot pass).

Not proven: at 60 and 120 Hz the test uses its short lists (3 aimed and 2 clear balls per speed, 1 side offset for folded fingers); only 90 Hz runs the full lists. The fast native library did not load in any run (`GLIBC_2.43' not found`); this test is not about crowds. No pictures: somebody with a screen still has to look at the ball meeting the hand.

Lint and node-arch passed before the first commit. `sketch:load` not run: no script changed.

| # | arguments | exit | seconds | verdict line |
|---|---|---|---|---|
| 1 | --hz=60 --part=aimed | 0 | 13 | island_ram_test: PASS (9 checks) |
| 2 | --hz=60 --part=folded | 0 | 10 | island_ram_test: PASS (10 checks) |
| 3 | --hz=60 --part=moves | 0 | 10 | island_ram_test: PASS (15 checks) |
| 4 | --hz=90 --part=aimed | 0 | 37 | island_ram_test: PASS (9 checks) |
| 5 | --hz=90 --part=folded | 0 | 23 | island_ram_test: PASS (38 checks) |
| 6 | --hz=90 --part=moves | 0 | 10 | island_ram_test: PASS (15 checks) |
| 7 | --hz=120 --part=aimed | 0 | 14 | island_ram_test: PASS (9 checks) |
| 8 | --hz=120 --part=folded | 0 | 10 | island_ram_test: PASS (10 checks) |
| 9 | --hz=120 --part=moves | 0 | 11 | island_ram_test: PASS (15 checks) |
| 10 | --hz=60 --part=aimed --plant-near-miss | 1 | 11 | island_ram_test: FAIL (3 of 9 checks) |
| 11 | --hz=60 --part=aimed --plant-air | 1 | 11 | island_ram_test: FAIL (6 of 9 checks) |
| 12 | --hz=60 --part=aimed --plant-fetch | 1 | 13 | island_ram_test: FAIL (3 of 9 checks) |
| 13 | --hz=60 --part=aimed --plant-high | 1 | 13 | island_ram_test: FAIL (6 of 9 checks) |
| 14 | --hz=60 --part=folded --plant-wide-palm | 1 | 9 | island_ram_test: FAIL (1 of 10 checks) |
| 15 | --hz=60 --part=moves --plant-any-way | 1 | 10 | island_ram_test: FAIL (3 of 15 checks) |
| 16 | --hz=60 --part=moves --plant-push | 1 | 10 | island_ram_test: FAIL (1 of 15 checks) |
| 17 | --hz=90 --part=aimed --plant-near-miss | 1 | 32 | island_ram_test: FAIL (3 of 9 checks) |
| 18 | --hz=90 --part=aimed --plant-air | 1 | 31 | island_ram_test: FAIL (6 of 9 checks) |
| 19 | --hz=90 --part=aimed --plant-fetch | 1 | 33 | island_ram_test: FAIL (3 of 9 checks) |
| 20 | --hz=90 --part=aimed --plant-high | 1 | 40 | island_ram_test: FAIL (6 of 9 checks) |
| 21 | --hz=90 --part=folded --plant-wide-palm | 1 | 23 | island_ram_test: FAIL (2 of 38 checks) |
| 22 | --hz=90 --part=moves --plant-any-way | 1 | 11 | island_ram_test: FAIL (3 of 15 checks) |
| 23 | --hz=90 --part=moves --plant-push | 1 | 10 | island_ram_test: FAIL (1 of 15 checks) |
| 24 | --hz=120 --part=aimed --plant-near-miss | 1 | 14 | island_ram_test: FAIL (3 of 9 checks) |
| 25 | --hz=120 --part=aimed --plant-air | 1 | 15 | island_ram_test: FAIL (6 of 9 checks) |
| 26 | --hz=120 --part=aimed --plant-fetch | 1 | 16 | island_ram_test: FAIL (3 of 9 checks) |
| 27 | --hz=120 --part=aimed --plant-high | 1 | 16 | island_ram_test: FAIL (6 of 9 checks) |
| 28 | --hz=120 --part=folded --plant-wide-palm | 1 | 11 | island_ram_test: FAIL (1 of 10 checks) |
| 29 | --hz=120 --part=moves --plant-any-way | 1 | 12 | island_ram_test: FAIL (3 of 15 checks) |
| 30 | --hz=120 --part=moves --plant-push | 1 | 11 | island_ram_test: FAIL (1 of 15 checks) |

## Lines per run

### --hz=60 --part=aimed

```
[60 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 2.4 m -> PASS
[60 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 2.4 m -> PASS
[60 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 2.4 m -> PASS
```

### --hz=60 --part=folded

none

### --hz=60 --part=moves

none

### --hz=90 --part=aimed

```
[90 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [], nearest 2.4 m -> PASS
[90 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [], nearest 2.4 m -> PASS
[90 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [], nearest 2.4 m -> PASS
```

### --hz=90 --part=folded

none

### --hz=90 --part=moves

none

### --hz=120 --part=aimed

```
[120 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 2.4 m -> PASS
[120 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 2.4 m -> PASS
[120 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 2.4 m -> PASS
```

### --hz=120 --part=folded

none

### --hz=120 --part=moves

none

### --hz=60 --part=aimed --plant-near-miss

```
[60 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 6.8 m -> FAIL
[60 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 11.5 m -> FAIL
[60 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 12.4 m -> FAIL
```

### --hz=60 --part=aimed --plant-air

```
[60 Hz, 14 m/s: the blow falls when the ball touches the drawn hand] 3.00 m of air at most -> FAIL
[60 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 6.8 m -> FAIL
[60 Hz, 20 m/s: the blow falls when the ball touches the drawn hand] 3.00 m of air at most -> FAIL
[60 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 11.5 m -> FAIL
[60 Hz, 28 m/s: the blow falls when the ball touches the drawn hand] 3.00 m of air at most -> FAIL
[60 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 12.4 m -> FAIL
```

### --hz=60 --part=aimed --plant-fetch

```
[60 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 0.0 m -> FAIL
[60 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 0.0 m -> FAIL
[60 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest -0.3 m -> FAIL
```

### --hz=60 --part=aimed --plant-high

```
[60 Hz, 14 m/s: a ball aimed at him meets him] 0 of 3, missed at [-4.0, 0.0, 4.0] -> FAIL
[60 Hz, 14 m/s: the blow falls when the ball touches the drawn hand] 0.00 m of air at most -> FAIL
[60 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 3.5 m -> PASS
[60 Hz, 20 m/s: a ball aimed at him meets him] 0 of 3, missed at [-4.0, 0.0, 4.0] -> FAIL
[60 Hz, 20 m/s: the blow falls when the ball touches the drawn hand] 0.00 m of air at most -> FAIL
[60 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 3.5 m -> PASS
[60 Hz, 28 m/s: a ball aimed at him meets him] 0 of 3, missed at [-4.0, 0.0, 4.0] -> FAIL
[60 Hz, 28 m/s: the blow falls when the ball touches the drawn hand] 0.00 m of air at most -> FAIL
[60 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 3.5 m -> PASS
```

### --hz=60 --part=folded --plant-wide-palm

```
[60 Hz: with folded fingers only a touch of the drawn hand is a ram] 9 met, 0 passed, 1.75 m of air at most, too far off at [[13.0, -1.0, 0.75], [14.0, -1.0, 1.75]] -> FAIL
```

### --hz=60 --part=moves --plant-any-way

```
[60 Hz: a ball that drives away from him is no ram] 0.00 m of air at least -> FAIL
[60 Hz: cut at 28 m/s, then a slow ball: he stands upright and faces the way of the cut] way (0.0, 0.0, 1.0), turned [X: (1.0, 0.0, 0.0), Y: (0.0, 1.0, 0.0), Z: (0.0, 0.0, 1.0)] -> FAIL
[60 Hz: cut at 0 m/s, then a slow ball: he stands upright and faces the way of the cut] way (0.118736, 0.0, 0.992926), turned [X: (1.0, 0.0, 0.0), Y: (0.0, 1.0, 0.0), Z: (0.0, 0.0, 1.0)] -> FAIL
```

### --hz=60 --part=moves --plant-push

```
[60 Hz: the ball's path is the same without him] 0.0088 m apart at the end -> FAIL
```

### --hz=90 --part=aimed --plant-near-miss

```
[90 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [-9.5, -8.6, -7.8, -7.2, -6.7, 6.7, 7.2, 7.8, 8.6, 9.5], nearest 6.8 m -> FAIL
[90 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [-9.5, -8.6, -7.8, -7.2, -6.7, 6.7, 7.2, 7.8, 8.6, 9.5], nearest 11.5 m -> FAIL
[90 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [-9.5, -8.6, -7.8, -7.2, -6.7, 6.7, 7.2, 7.8, 8.6, 9.5], nearest 12.5 m -> FAIL
```

### --hz=90 --part=aimed --plant-air

```
[90 Hz, 14 m/s: the blow falls when the ball touches the drawn hand] 3.00 m of air at most -> FAIL
[90 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [-9.5, -8.6, -7.8, -7.2, -6.7, 6.7, 7.2, 7.8, 8.6, 9.5], nearest 6.8 m -> FAIL
[90 Hz, 20 m/s: the blow falls when the ball touches the drawn hand] 3.00 m of air at most -> FAIL
[90 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [-9.5, -8.6, -7.8, -7.2, -6.7, 6.7, 7.2, 7.8, 8.6, 9.5], nearest 11.5 m -> FAIL
[90 Hz, 28 m/s: the blow falls when the ball touches the drawn hand] 3.00 m of air at most -> FAIL
[90 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [-9.5, -8.6, -7.8, -7.2, -6.7, 6.7, 7.2, 7.8, 8.6, 9.5], nearest 12.5 m -> FAIL
```

### --hz=90 --part=aimed --plant-fetch

```
[90 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [-9.5, -8.6, -7.8, -7.2, -6.7, 6.7, 7.2, 7.8, 8.6, 9.5], nearest -0.2 m -> FAIL
[90 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [-9.5, -8.6, -7.8, -7.2, -6.7, 6.7, 7.2, 7.8, 8.6, 9.5], nearest -0.3 m -> FAIL
[90 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [-9.5, -8.6, -7.8, -7.2, -6.7, 6.7, 7.2, 7.8, 8.6, 9.5], nearest -0.3 m -> FAIL
```

### --hz=90 --part=aimed --plant-high

```
[90 Hz, 14 m/s: a ball aimed at him meets him] 0 of 10, missed at [-4.0, -3.1, -2.2, -1.3, -0.4, 0.4, 1.3, 2.2, 3.1, 4.0] -> FAIL
[90 Hz, 14 m/s: the blow falls when the ball touches the drawn hand] 0.00 m of air at most -> FAIL
[90 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [], nearest 3.5 m -> PASS
[90 Hz, 20 m/s: a ball aimed at him meets him] 0 of 10, missed at [-4.0, -3.1, -2.2, -1.3, -0.4, 0.4, 1.3, 2.2, 3.1, 4.0] -> FAIL
[90 Hz, 20 m/s: the blow falls when the ball touches the drawn hand] 0.00 m of air at most -> FAIL
[90 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [], nearest 3.5 m -> PASS
[90 Hz, 28 m/s: a ball aimed at him meets him] 0 of 10, missed at [-4.0, -3.1, -2.2, -1.3, -0.4, 0.4, 1.3, 2.2, 3.1, 4.0] -> FAIL
[90 Hz, 28 m/s: the blow falls when the ball touches the drawn hand] 0.00 m of air at most -> FAIL
[90 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 10 of 10, counted at [], nearest 3.5 m -> PASS
```

### --hz=90 --part=folded --plant-wide-palm

```
[90 Hz: with folded fingers only a touch of the drawn hand is a ram] 36 met, 0 passed, 1.75 m of air at most, too far off at [[13.0, -3.0, 1.0], [13.0, -1.0, 1.0], [13.0, 1.0, 1.0], [13.0, 3.0, 1.0], [14.0, -3.0, 1.75], [14.0, -1.0, 1.75], [14.0, 1.0, 1.75], [14.0, 3.0, 1.75]] -> FAIL
[90 Hz: some of them meet him and some pass him] 36 met, 0 passed -> FAIL
```

### --hz=90 --part=moves --plant-any-way

```
[90 Hz: a ball that drives away from him is no ram] 0.00 m of air at least -> FAIL
[90 Hz: cut at 28 m/s, then a slow ball: he stands upright and faces the way of the cut] way (0.0, 0.0, 1.0), turned [X: (1.0, 0.0, 0.0), Y: (0.0, 1.0, 0.0), Z: (0.0, 0.0, 1.0)] -> FAIL
[90 Hz: cut at 0 m/s, then a slow ball: he stands upright and faces the way of the cut] way (0.118736, 0.0, 0.992926), turned [X: (1.0, 0.0, 0.0), Y: (0.0, 1.0, 0.0), Z: (0.0, 0.0, 1.0)] -> FAIL
```

### --hz=90 --part=moves --plant-push

```
[90 Hz: the ball's path is the same without him] 0.0143 m apart at the end -> FAIL
```

### --hz=120 --part=aimed --plant-near-miss

```
[120 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 6.8 m -> FAIL
[120 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 11.5 m -> FAIL
[120 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 12.6 m -> FAIL
```

### --hz=120 --part=aimed --plant-air

```
[120 Hz, 14 m/s: the blow falls when the ball touches the drawn hand] 3.00 m of air at most -> FAIL
[120 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 6.8 m -> FAIL
[120 Hz, 20 m/s: the blow falls when the ball touches the drawn hand] 3.00 m of air at most -> FAIL
[120 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 11.5 m -> FAIL
[120 Hz, 28 m/s: the blow falls when the ball touches the drawn hand] 3.00 m of air at most -> FAIL
[120 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 12.6 m -> FAIL
```

### --hz=120 --part=aimed --plant-fetch

```
[120 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 0.0 m -> FAIL
[120 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest 0.0 m -> FAIL
[120 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [-6.7, 6.7], nearest -0.1 m -> FAIL
```

### --hz=120 --part=aimed --plant-high

```
[120 Hz, 14 m/s: a ball aimed at him meets him] 0 of 3, missed at [-4.0, 0.0, 4.0] -> FAIL
[120 Hz, 14 m/s: the blow falls when the ball touches the drawn hand] 0.00 m of air at most -> FAIL
[120 Hz, 14 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 3.5 m -> PASS
[120 Hz, 20 m/s: a ball aimed at him meets him] 0 of 3, missed at [-4.0, 0.0, 4.0] -> FAIL
[120 Hz, 20 m/s: the blow falls when the ball touches the drawn hand] 0.00 m of air at most -> FAIL
[120 Hz, 20 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 3.5 m -> PASS
[120 Hz, 28 m/s: a ball aimed at him meets him] 0 of 3, missed at [-4.0, 0.0, 4.0] -> FAIL
[120 Hz, 28 m/s: the blow falls when the ball touches the drawn hand] 0.00 m of air at most -> FAIL
[120 Hz, 28 m/s: a ball that passes clear of the hand is no ram] he waited for 2 of 2, counted at [], nearest 3.5 m -> PASS
```

### --hz=120 --part=folded --plant-wide-palm

```
[120 Hz: with folded fingers only a touch of the drawn hand is a ram] 9 met, 0 passed, 1.75 m of air at most, too far off at [[12.5, -1.0, 0.75], [13.0, -1.0, 1.0], [14.0, -1.0, 1.75]] -> FAIL
```

### --hz=120 --part=moves --plant-any-way

```
[120 Hz: a ball that drives away from him is no ram] 0.00 m of air at least -> FAIL
[120 Hz: cut at 28 m/s, then a slow ball: he stands upright and faces the way of the cut] way (0.0, 0.0, 1.0), turned [X: (1.0, 0.0, 0.0), Y: (0.0, 1.0, 0.0), Z: (0.0, 0.0, 1.0)] -> FAIL
[120 Hz: cut at 0 m/s, then a slow ball: he stands upright and faces the way of the cut] way (0.118736, 0.0, 0.992926), turned [X: (1.0, 0.0, 0.0), Y: (0.0, 1.0, 0.0), Z: (0.0, 0.0, 1.0)] -> FAIL
```

### --hz=120 --part=moves --plant-push

```
[120 Hz: the ball's path is the same without him] 0.0231 m apart at the end -> FAIL
```
