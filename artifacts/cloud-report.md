import not clean (second import pass ended in SIGABRT in both trees; the imported files are there)

# Ball gap measurement

Finished: 54 of 54 games (gap.sh exits 2 only because its last summary line looks for control yard logs, which do not exist). All 25 tests done; the three that hit the 600 s limit passed here with a longer one. No game file changed. Control: ddf34cd3. The native horde_stepper library did not load, so the slower script path ran.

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
0.6-start4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 154.3, first hit at 141.3, first machine within 25 m at 136.3, hits 11 
2.4-start4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 194.8, first hit at 141.3, first machine within 25 m at 136.3, hits 11 
0.6-start5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 77.9, first hit at 65.7, first machine within 25 m at 62.4, hits 11 
2.4-start5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 104.9, first hit at 66.1, first machine within 25 m at 62.4, hits 11 
2.0-start4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 169.0, first hit at 141.3, first machine within 25 m at 136.3, hits 11 
control-start4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at -1.0, first hit at 178.0, first machine within 25 m at 136.3, hits 18 
2.4-start6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 83.0, first hit at 48.0, first machine within 25 m at 42.8, hits 11 
2.0-start5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 99.9, first hit at 66.1, first machine within 25 m at 62.4, hits 11 
0.6-start6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 61.6, first hit at 47.9, first machine within 25 m at 42.8, hits 11 
2.0-start6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 77.3, first hit at 48.0, first machine within 25 m at 42.8, hits 11 
0.6-roll1-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
control-start5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 238.4, first hit at 181.2, first machine within 25 m at 182.3, hits 18 
2.4-roll1-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
0.6-roll4-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
2.4-roll4-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
0.6-roll7-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
control-start6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 213.3, first hit at 181.2, first machine within 25 m at 42.8, hits 14 
2.4-roll7-10 exit 0, script errors 0, contact watch 0:  hits 5, of them heat 0, near misses 1
0.6-roll1-14 exit 0, script errors 0, contact watch 0:  hits 2, of them heat 0, near misses 20
2.4-roll1-14 exit 0, script errors 0, contact watch 0:  hits 2, of them heat 0, near misses 20
0.6-roll4-14 exit 0, script errors 0, contact watch 0:  hits 1, of them heat 0, near misses 19
2.4-roll4-14 exit 0, script errors 0, contact watch 0:  hits 1, of them heat 0, near misses 19
0.6-roll7-14 exit 0, script errors 0, contact watch 0:  hits 3, of them heat 0, near misses 20
2.4-yard1 exit 0, script errors 0, contact watch 0: 1 hull 100, dead at 30.6, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-roll7-14 exit 0, script errors 0, contact watch 0:  hits 3, of them heat 0, near misses 20
0.6-yard1 exit 0, script errors 0, contact watch 0: 1 hull 100, dead at 14.3, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard1 exit 0, script errors 0, contact watch 0: 1 hull 100, dead at 25.8, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
0.6-yard2 exit 0, script errors 0, contact watch 0: 2 hull 100, dead at 13.7, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-yard2 exit 0, script errors 0, contact watch 0: 2 hull 100, dead at 23.4, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard2 exit 0, script errors 0, contact watch 0: 2 hull 100, dead at 25.8, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
0.6-yard3 exit 0, script errors 0, contact watch 0: 3 hull 100, dead at 14.3, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-yard3 exit 0, script errors 0, contact watch 0: 3 hull 100, dead at 30.6, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard3 exit 0, script errors 0, contact watch 0: 3 hull 100, dead at 25.8, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
0.6-yard4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 13.0, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-yard4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 30.6, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard4 exit 0, script errors 0, contact watch 0: 4 hull 100, dead at 25.8, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-yard5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 23.5, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
0.6-yard5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 15.7, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard5 exit 0, script errors 0, contact watch 0: 5 hull 100, dead at 25.9, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
0.6-yard6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 14.2, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.4-yard6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 30.7, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
2.0-yard6 exit 0, script errors 0, contact watch 0: 6 hull 100, dead at 25.9, first hit at 1.8, first machine within 25 m at 0.0, hits 10 
== rolling, 0.6 against 2.4: the same lines?
pace 10 seed 1 identical
pace 10 seed 4 identical
pace 10 seed 7 identical
pace 14 seed 1 identical
pace 14 seed 4 identical
pace 14 seed 7 identical
== who hit, start
0.6-start1:      11 chaser 
0.6-start2:      11 chaser 
0.6-start3:      11 chaser 
0.6-start4:      11 chaser 
0.6-start5:      11 chaser 
0.6-start6:       1 boom_tender      10 chaser 
2.0-start1:      11 chaser 
2.0-start2:      11 chaser 
2.0-start3:      10 chaser       1 hooker 
2.0-start4:      11 chaser 
2.0-start5:      11 chaser 
2.0-start6:       2 boom_tender       9 chaser 
2.4-start1:      11 chaser 
2.4-start2:      11 chaser 
2.4-start3:      10 chaser       1 hooker 
2.4-start4:       8 chaser       3 silt_boil 
2.4-start5:      11 chaser 
2.4-start6:       2 boom_tender       9 chaser 
control-start1:       2 boom_tender       8 chaser       1 lobber       1 ramp_flipper       2 silt_boil 
control-start2:       6 boom_tender       5 chaser       6 hooker       1 lobber       3 ramp_flipper       2 silt_boil 
control-start3:       2 chaser      10 hooker 
control-start4:      11 chaser       5 lobber       1 ramp_flipper       1 silt_boil 
control-start5:       5 chaser       3 lobber       1 plated_brute       7 ramp_flipper       2 silt_boil 
control-start6:       1 boom_tender       6 chaser       1 hooker       1 plated_brute       2 ramp_flipper       3 silt_boil 
== longest stay in a state, start and yard together
0.6 boom_tender live: longest 0.36 s, warning shown 100% of the time
0.6 boom_tender roam: longest 78.56 s, warning shown 0% of the time
0.6 boom_tender warn: longest 1.11 s, warning shown 100% of the time
0.6 chaser chase: longest 154.32 s, warning shown 0% of the time
0.6 chaser gather: longest 0.31 s, warning shown 0% of the time
0.6 chaser lunge: longest 0.34 s, warning shown 100% of the time
0.6 chaser recover: longest 0.76 s, warning shown 0% of the time
0.6 chaser windup: longest 0.61 s, warning shown 100% of the time
0.6 hooker roam: longest 108.32 s, warning shown 0% of the time
0.6 plated_brute roam: longest 154.32 s, warning shown 0% of the time
0.6 ramp_flipper roam: longest 63.31 s, warning shown 0% of the time
0.6 warden idle: longest 154.32 s, warning shown 0% of the time
2.0 boom_tender live: longest 0.53 s, warning shown 60% of the time
2.0 boom_tender roam: longest 92.69 s, warning shown 0% of the time
2.0 boom_tender warn: longest 1.11 s, warning shown 100% of the time
2.0 chaser chase: longest 169.03 s, warning shown 0% of the time
2.0 chaser gather: longest 0.31 s, warning shown 0% of the time
2.0 chaser lunge: longest 0.34 s, warning shown 100% of the time
2.0 chaser recover: longest 0.76 s, warning shown 0% of the time
2.0 chaser windup: longest 0.61 s, warning shown 100% of the time
2.0 hooker live: longest 0.01 s, warning shown 100% of the time
2.0 hooker roam: longest 123.03 s, warning shown 0% of the time
2.0 hooker warn: longest 1.01 s, warning shown 100% of the time
2.0 mag_trapper roam: longest 6.56 s, warning shown 0% of the time
2.0 plated_brute roam: longest 169.03 s, warning shown 0% of the time
2.0 ramp_flipper roam: longest 78.02 s, warning shown 0% of the time
2.0 warden idle: longest 169.03 s, warning shown 0% of the time
2.4 boom_tender live: longest 0.53 s, warning shown 60% of the time
2.4 boom_tender roam: longest 107.58 s, warning shown 0% of the time
2.4 boom_tender warn: longest 1.11 s, warning shown 100% of the time
2.4 chaser chase: longest 194.84 s, warning shown 0% of the time
2.4 chaser gather: longest 0.31 s, warning shown 0% of the time
2.4 chaser lunge: longest 0.34 s, warning shown 100% of the time
2.4 chaser recover: longest 0.76 s, warning shown 0% of the time
2.4 chaser windup: longest 0.61 s, warning shown 100% of the time
2.4 hooker live: longest 0.01 s, warning shown 100% of the time
2.4 hooker roam: longest 148.84 s, warning shown 0% of the time
2.4 hooker warn: longest 1.01 s, warning shown 100% of the time
2.4 mag_trapper roam: longest 13.84 s, warning shown 0% of the time
2.4 plated_brute roam: longest 194.84 s, warning shown 0% of the time
2.4 ramp_flipper roam: longest 103.83 s, warning shown 0% of the time
2.4 warden idle: longest 194.84 s, warning shown 0% of the time
control boom_tender live: longest 0.86 s, warning shown 93% of the time
control boom_tender roam: longest 177.26 s, warning shown 0% of the time
control boom_tender warn: longest 1.11 s, warning shown 100% of the time
control chaser chase: longest 240.00 s, warning shown 0% of the time
control chaser lunge: longest 0.42 s, warning shown 100% of the time
control chaser recover: longest 1.06 s, warning shown 0% of the time
control chaser windup: longest 0.71 s, warning shown 100% of the time
control hooker live: longest 0.40 s, warning shown 100% of the time
control hooker roam: longest 194.00 s, warning shown 0% of the time
control hooker warn: longest 1.01 s, warning shown 100% of the time
control mag_trapper live: longest 3.66 s, warning shown 100% of the time
control mag_trapper roam: longest 101.99 s, warning shown 0% of the time
control mag_trapper warn: longest 1.11 s, warning shown 100% of the time
control plated_brute live: longest 0.74 s, warning shown 100% of the time
control plated_brute roam: longest 240.00 s, warning shown 0% of the time
control plated_brute warn: longest 1.11 s, warning shown 100% of the time
control ramp_flipper live: longest 0.40 s, warning shown 100% of the time
control ramp_flipper roam: longest 193.89 s, warning shown 0% of the time
control ramp_flipper warn: longest 1.01 s, warning shown 100% of the time
control warden idle: longest 240.00 s, warning shown 0% of the time
```
## Tests (tests.sh)
```
mine GREEN attack_hold exit 0, script errors 0, 17 s: attack_hold_test: PASS (17 checks)
mine RED attack_sheet exit 1, script errors 0, 25 s: attack_sheet_test: FAIL (1 of 18 checks)
mine GREEN challenge_dials_stage exit 0, script errors 0, 41 s: challenge_dials_stage_test: PASS (47 checks)
mine GREEN on_the_hook exit 0, script errors 0, 134 s: on_the_hook_test: PASS (79 checks)
mine GREEN key_room exit 0, script errors 0, 5 s: key_room_test: PASS (110 checks)
mine GREEN run_tier_dials exit 0, script errors 0, 63 s: run_tier_dials_test: PASS (283 checks)
mine RED chaser_lobber_plated_brute_hooker_secondary exit 1, script errors 0, 49 s: chaser_lobber_plated_brute_hooker_secondary_test: FAIL (3 of 21 checks)
mine RED stop_threat exit 1, script errors 0, 269 s: stop_threat_test: FAIL (3 of 48 checks)
mine GREEN fight_attackers exit 0, script errors 0, 299 s: fight_attackers_test: PASS (16 checks)
mine GREEN attack_budget exit 0, script errors 0, 184 s: attack_budget_test: PASS (25 checks)
mine GREEN attack_budget_late exit 0, script errors 0, 150 s: attack_budget_late_test: PASS (21 checks)
mine GREEN waiting_places exit 0, script errors 0, 14 s: waiting_places_test: PASS (14 checks)
mine GREEN hurt_steps exit 0, script errors 0, 32 s: hurt_steps_test: PASS (43 checks)
mine GREEN fight_places exit 0, script errors 0, 189 s: fight_places_test: PASS (15 checks)
mine RED challenge_dials_brindle exit 1, script errors 0, 35 s: challenge_dials_brindle_test: FAIL (3 of 20 checks)
mine GREEN hit_scrape exit 0, script errors 0, 40 s: hit_scrape_test: PASS (34 checks)
mine GREEN blow_fields exit 0, script errors 0, 5 s: blow_fields_test: PASS (37 checks)
mine TIMEOUT lone_attack exit 124, script errors 0, 600 s: 
mine GREEN big_hit exit 0, script errors 0, 269 s: big_hit_test: PASS (170 checks)
mine RED pack_telegraph_record exit 1, script errors 0, 66 s: pack_telegraph_record_test: FAIL (5 of 276 checks)
mine GREEN horde_correctness_regression exit 0, script errors 0, 39 s: horde_correctness_regression_test: PASS (77 checks)
mine RED landing_shockwave exit 0, script errors 1, 41 s: landing_shockwave_test: PASS
mine GREEN chaser_circled exit 0, script errors 0, 167 s: chaser_circled_test: PASS (24 checks)
mine TIMEOUT taking_turns exit 124, script errors 0, 600 s: 
mine TIMEOUT telegraph_timing_pack exit 124, script errors 0, 600 s: 
control RED attack_sheet exit 1, script errors 0, 19 s: attack_sheet_test: FAIL (1 of 18 checks)
control ABSENT lone_attack
control RED challenge_dials_brindle exit 1, script errors 0, 36 s: challenge_dials_brindle_test: FAIL (3 of 20 checks)
control GREEN chaser_lobber_plated_brute_hooker_secondary exit 0, script errors 0, 51 s: chaser_lobber_plated_brute_hooker_secondary_test: PASS (21 checks)
control ABSENT taking_turns
control GREEN landing_shockwave exit 0, script errors 0, 42 s: landing_shockwave_test: PASS
control RED pack_telegraph_record exit 1, script errors 0, 72 s: pack_telegraph_record_test: FAIL (8 of 274 checks)
control GREEN stop_threat exit 0, script errors 0, 195 s: stop_threat_test: PASS (48 checks)
control TIMEOUT telegraph_timing_pack exit 124, script errors 0, 600 s: 
== attack_sheet: < only mine, > only control
same failing lines, 1
== chaser_lobber_plated_brute_hooker_secondary: < only mine, > only control
< [13 brute primary slam primes shield-charge]  -> FAIL
< [14 brute after slam commits 0.85 s 16 m HAZARD shield-charge lane] tell -1.000 s (min 0.90), lane_ok false -> FAIL
< [15 baiting charge into Tier 5 destructible breaks it at Heft 1 & strips outer plate] wall intact, plates 1, popped 0, cause , stunned false -> FAIL
== stop_threat: < only mine, > only control
< [120 Hz: death comes 7 to 9 s after the first hit] -1.00 s, 8 hits -> FAIL
< [60 Hz: death comes 7 to 9 s after the first hit] -1.00 s, 8 hits -> FAIL
< [90 Hz: death comes 7 to 9 s after the first hit] -1.00 s, 8 hits -> FAIL
== challenge_dials_brindle: < only mine, > only control
same failing lines, 3
== lone_attack: < only mine, > only control
same failing lines, 0
== pack_telegraph_record: < only mine, > only control
> [kite_drone pre-shoot is its warn] record 0.80, warn_seconds 0.90 -> FAIL
> [line_cutter pre-shoot is its warn] record 0.75, warn_seconds 0.90 -> FAIL
> [splitter_pod recovery measured] no recover in 1500 frames -> FAIL
== landing_shockwave: < only mine, > only control
< SCRIPT ERROR: Invalid type in function '_kinds' in base 'SceneTree (landing_shockwave_test.gd)'. The Object-derived class of argument 1 (previously freed) is not a subclass of the expected argument class.
== taking_turns: < only mine, > only control
same failing lines, 0
== telegraph_timing_pack: < only mine, > only control
> [chaser 50 solo spawns attacked] 25 of 50 attacked; skips ["no attack in 600 frames", "no attack in 600 frames"] -> FAIL
> [line_cutter lead matches the record] lead 0.911..0.911 s, record pre_shoot 0.75 s, within one tick -> FAIL
```
## Timed-out tests again, unchanged, limit 2300 s (and landing_shockwave once more)
```
mine GREEN taking_turns exit 0, script errors 0, 762 s: taking_turns_test: PASS (49 checks)
control RED telegraph_timing_pack exit 1, script errors 0, 782 s: telegraph_timing_pack_test: FAIL (5 of 273 checks)
mine GREEN telegraph_timing_pack exit 0, script errors 0, 787 s: telegraph_timing_pack_test: PASS (291 checks)
mine GREEN landing_shockwave exit 0, script errors 0, 39 s: landing_shockwave_test: PASS
mine GREEN lone_attack exit 0, script errors 0, 871 s: lone_attack_test: PASS (8 checks)
```

## Failing lines of reds that are not listed above
attack_sheet (same on control): `[map reads every constant it names] got ["missing constant boss/waking.gd:ATTACK_PERIOD", "missing constant boss/waking.gd:PIT_PERIOD", ...`
challenge_dials_brindle (same on control): `[next slag is scheduled on the hazard's own warn] got -50.0, want 8.025`, `[wall stun enters] recover`, `[wall stun is WALL_STUN x2] got 1.0, want 7.2`
pack_telegraph_record (all 5 also on control): mag_trapper recovery measured 0.000 s, mag_trapper drift in recovery, ramp_flipper recovery 1.211 s, boom_tender recovery 2.011 s, pit_jaw drift 5.400 m
landing_shockwave: red once by a script error at line 166 (a freed machine passed to `_kinds`), while printing PASS; green when run again, so it is not steady
telegraph_timing_pack (control only, green here): chaser 25 of 50 solo spawns attacked; line_cutter lead 0.911 s against 0.75; kite_drone lead 0.911 s against 0.80; splitter_pod 0 of 50 attacked; kinds outside: chaser, splitter_pod

## Plain reading of the games
- Rolling ball: 0.6 and 2.4 gave identical lines in all six cases, so the number did nothing there.
- Standing at the start, mean of six places, first hit to death: about 13 s at 0.6, 27 s at 2.0, 35 s at 2.4. Control is usually hit much later and was still alive at 240 s twice.
- Standing beside a yard pack, mean death: 14 s at 0.6, 26 s at 2.0, 28 s at 2.4. No control games here.

## Not proven, open
- Red only in this checkout: three brute lines, and the three stop_threat lines (ball not dead after 8 hits). This checkout differs from control by more than the gap, so the cause is not isolated.
- lone_attack and taking_turns do not exist on control.
- No picture, frame time or sound was judged.

Note: a second session ran this same job and holds claude/ball-gap, so this copy is on claude/ball-gap-2. Neither branch was overwritten.
