# Trestle test: this commit against the parent's source

Commit 1351a23c6eaa. Test: tests/park_trestle_under_rescue_test.gd. Its first five lines name no --fixed-fps, so none was used. Own XDG_DATA_HOME per run, 30 minute limit.

Set-up: the import's editor step ends in SIGABRT on this machine (import-stamp tried twice: "the second import was not clean", no stamp; one direct pass: exit 134). All 4973 imported files are present; the tests ran on them. The horde_stepper native library did not load (GLIBC_2.43 missing), in every run.

## 1. This commit

### now 1: exit 1, FAIL
```
[a ball under the standing trough stays on the floor] highest 5.3, floor 4.1 -> PASS
[a ball under the standing trough is never teleported] largest one-tick move 0.0 m -> PASS
[the ride starts at the mouth]  -> PASS
[a ball beside the spans as they fall stays on the floor] highest 4.4, floor 3.2 -> PASS
[a ball beside the spans as they fall is never teleported] largest one-tick move 0.0 m -> PASS
[the ride was lost at once, and every span still came down] [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0] -> FAIL
[a ball under the floor is still rescued] ball (-456.8055, 110.7904, -645.7572), floor there 109.0 -> PASS
park_trestle_under_rescue_test: FAIL (1 of 7 checks)
```

### now 2: exit 1, FAIL
```
[a ball under the standing trough stays on the floor] highest 5.3, floor 4.1 -> PASS
[a ball under the standing trough is never teleported] largest one-tick move 0.0 m -> PASS
[the ride starts at the mouth]  -> PASS
[a ball beside the spans as they fall stays on the floor] highest 4.4, floor 3.2 -> PASS
[a ball beside the spans as they fall is never teleported] largest one-tick move 0.0 m -> PASS
[the ride was lost at once, and every span still came down] [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0] -> FAIL
[a ball under the floor is still rescued] ball (-456.8055, 110.7904, -645.7572), floor there 109.0 -> PASS
park_trestle_under_rescue_test: FAIL (1 of 7 checks)
```

Line 2 (parent's source): not run yet.
