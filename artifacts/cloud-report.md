import not clean (second pass SIGABRT; all 4,939 files named by the import records are present)

# Shop-shut check of 7a208c4979

**`dam_shop_shut` is red, so none of the 18 planted faults was run.** Nothing was repaired and no test changed. No change for a player or builder.

| Test | Result | SCRIPT ERROR |
| --- | --- | --- |
| dam_shop_shut (90 fps) | exit 1, `FAIL (7 of 93 checks)`; same when repeated | 0 |
| hook_rack | exit 0, `PASS` (125 ok lines) | 0 |
| rack_name (60 fps) | exit 0, `PASS (54 checks)` | 0 |
| shop_hook_stock | exit 0, `PASS (16 checks)` | 0 |
| greeting_at_the_rack | exit 0, `PASS (8 checks)` | 0 |
| dam_warden | exit 0, `PASS (132 checks)` | 0 |

The fast native crowd library did not load; the script path ran.

## Why it is red

The fault seems to be in the test. After the win it waits 5 s with the ball at (0, -1.1, 490), 72 m from the nearest prize. Racks may rise once the ball is over 40 m away, so they stand before measuring starts. A throwaway probe saw this: rack rising at 4.0 s there, still down at 5.0 s by the prizes.

## Open

- Move that wait near the prizes, rerun, then run the 18 faults.
- Not proven: that all seven checks pass after that change.

## dam_shop_shut prize lines

```
[prizes, time: they stand]  -> PASS
[prizes, time: while the ball is by them no shop comes] [{ "starts": 0.00833333333333, "stands": 0.00833333333333, "reasons": [] }, (8.254241, -2.594952, 541.6072)] -> FAIL
[nobody has taken one: still no shop] { "starts": 0.00833333333333, "stands": 0.00833333333333, "reasons": [] } -> FAIL
[it comes 20 s after the win and no later] { "starts": 0.00833333333333, "stands": 0.00833333333333, "reasons": [] } -> FAIL
[prizes, taken: they stand]  -> PASS
[prizes, taken: while the ball is by them no shop comes] [{ "starts": 0.00833333333333, "stands": 0.00833333333333, "reasons": [] }, (8.254241, -2.594952, 541.6072)] -> FAIL
[one is taken: it comes a second later] { "starts": 0.00833333333333, "stands": 0.00833333333333, "reasons": [] } -> FAIL
[prizes, far: they stand]  -> PASS
[prizes, far: while the ball is by them no shop comes] [{ "starts": 0.00833333333333, "stands": 0.00833333333333, "reasons": [] }, (8.254241, -2.594952, 541.6072)] -> FAIL
[the ball is far from all of them: it comes] { "starts": 0.00833333333333, "stands": 0.00833333333333, "reasons": [] } -> FAIL
```
