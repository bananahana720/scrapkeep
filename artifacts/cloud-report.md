import not clean (second pass aborted; all 4,936 imported files are there)

# shop-shut-check

Tested commit: `594fe5f2df`. No game code or test changed.

**`dam_shop_shut` is not green, so none of the 18 faults were run.**

| test | result line | checks | exit | SCRIPT ERROR lines |
|---|---|---|---|---|
| dam_shop_shut | `dam_shop_shut_test: PASS (84 checks)` | 84 | 0 | **2** |
| hook_rack | `hook_rack_test: PASS` | 125 | 0 | 0 |
| rack_name | `rack_name_test: PASS (54 checks)` | 54 | 0 | 0 |
| shop_hook_stock | `shop_hook_stock_test: PASS (16 checks)` | 16 | 0 | 0 |
| greeting_at_the_rack | `greeting_at_the_rack_test: PASS (8 checks)` | 8 | 0 | 0 |
| dam_warden | `dam_warden_test: PASS (132 checks)` | 132 | 0 | 0 |

## The problem

```
SCRIPT ERROR: Invalid access to property or key 'down' on a base object of type 'previously freed'.
  at: _rise (res://tests/dam_shop_shut_test.gd:88)
SCRIPT ERROR: Invalid access to property or key 'starts' on a base object of type 'Dictionary'.
  at: _prizes_first (res://tests/dam_shop_shut_test.gd:181)
```

A second run gave the same result. The PASS is false for "prizes come first". That part stops in its first case, after `prizes, time: they stand`. Never checked: no shop while the ball is by the prizes, the 20 s limit, the second after taking one, and coming when the ball is far away.

Likely cause, not proven: the test holds the ball still by the prizes, the park's exit net catches it (`flow.gd` `_caught_by_net`), the park is left and the rack the test holds is freed.

## Not proven

- Whether any planted fault is caught.
- The fast crowd library did not load; the slower script path ran.
- `sketch:load` not run (nothing changed). Lint and node-arch pass.

## Open

Fix the prize part of the test, then run all 18 faults (each old text matches exactly one place).
