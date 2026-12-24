import not clean (second import pass SIGABRT in both trees; 4,964 assets imported in each)

# Ball final: def77363 against control 544609b4

All 26 runs finished (21:45 UTC). No game file or test changed.

**The candidate is not all green: 17 of its 20 runs pass, 3 are red.**

1. Brute: 2 of 21 checks fail. No shield-charge warning is seen (-1.000 s, min 0.90) and the baited wall stays intact. The control passes (0.911 s). It fails the same way run alone, and with the control's test file, so the game change causes it and the test's new reset does not cure it.
2. `overdue_booking`: all 36 checks pass, but 3 script errors. The test's stand-in machines have no `kind`, which `volley_of` reads; this looks like a test problem, not a game crash.
3. `landing_shockwave`: passes, with 1 script error (freed object, test line 166) in the four-at-once run. Alone, once per tree: no error.

All four planted faults went red, as meant. `no-queue-repair` fails 6 real checks besides the script errors.

Not proven: the fast crowd library `horde_stepper` did not load here, so the slower script path ran. Whether error 3 is chance. Nothing was seen on a screen or heard.

No pull request (the worker instructions say none).

## result.txt

```
control GREEN chaser_lobber_plated_brute_hooker_secondary exit 0, script errors 0, 51 s: chaser_lobber_plated_brute_hooker_secondary_test: PASS (21 checks)
mine GREEN attack_body_push exit 0, script errors 0, 539 s: attack_body_push_test: PASS (139 checks)
mine GREEN attack_budget exit 0, script errors 0, 213 s: attack_budget_test: PASS (25 checks)
mine GREEN attack_budget_late exit 0, script errors 0, 182 s: attack_budget_late_test: PASS (21 checks)
mine GREEN big_hit exit 0, script errors 0, 342 s: big_hit_test: PASS (170 checks)
mine GREEN chaser_circled--only=120 exit 0, script errors 0, 143 s: chaser_circled_test: PASS (13 checks)
mine GREEN chaser_circled--only=60 exit 0, script errors 0, 100 s: chaser_circled_test: PASS (13 checks)
mine GREEN chaser_circled--only=90 exit 0, script errors 0, 116 s: chaser_circled_test: PASS (13 checks)
mine RED chaser_lobber_plated_brute_hooker_secondary exit 1, script errors 0, 58 s: chaser_lobber_plated_brute_hooker_secondary_test: FAIL (2 of 21 checks)
[14 brute after slam commits 0.85 s 16 m HAZARD shield-charge lane] tell -1.000 s (min 0.90), lane_ok true -> FAIL
[15 baiting charge into Tier 5 destructible breaks it at Heft 1 & strips outer plate] wall intact, plates 1, popped 0, cause , stunned false -> FAIL
chaser_lobber_plated_brute_hooker_secondary_test: FAIL (2 of 21 checks)
mine GREEN fight_attackers exit 0, script errors 0, 336 s: fight_attackers_test: PASS (16 checks)
mine GREEN harpoon_break exit 0, script errors 0, 152 s: harpoon_break_test: PASS
mine GREEN harpoon_rebound_cut exit 0, script errors 0, 45 s: harpoon_rebound_cut_test: PASS
mine GREEN hurt_steps exit 0, script errors 0, 35 s: hurt_steps_test: PASS (43 checks)
mine RED landing_shockwave exit 0, script errors 1, 42 s: landing_shockwave_test: PASS
SCRIPT ERROR: Invalid type in function '_kinds' in base 'SceneTree (landing_shockwave_test.gd)'. The Object-derived class of argument 1 (previously freed) is not a subclass of the expected argument class.
          at: _slam_on_chaser (res://tests/landing_shockwave_test.gd:166)
              [0] _slam_on_chaser (res://tests/landing_shockwave_test.gd:166)
              [1] _sim (res://tests/landing_shockwave_test.gd:43)
mine GREEN lone_attack exit 0, script errors 0, 937 s: lone_attack_test: PASS (8 checks)
mine RED overdue_booking exit 0, script errors 3, 2 s: overdue_booking_test: PASS (36 checks)
SCRIPT ERROR: Invalid call. Nonexistent 'String' constructor.
          at: volley_of (res://src/combat/attack_budget.gd:423)
              [0] volley_of (res://src/combat/attack_budget.gd:423)
              [1] _stamp (res://src/combat/attack_budget.gd:292)
SCRIPT ERROR: Invalid call. Nonexistent 'String' constructor.
          at: volley_of (res://src/combat/attack_budget.gd:423)
              [0] volley_of (res://src/combat/attack_budget.gd:423)
              [1] _stamp (res://src/combat/attack_budget.gd:292)
SCRIPT ERROR: Invalid call. Nonexistent 'String' constructor.
          at: volley_of (res://src/combat/attack_budget.gd:423)
              [0] volley_of (res://src/combat/attack_budget.gd:423)
              [1] _stamp (res://src/combat/attack_budget.gd:292)
mine GREEN ram_finishes exit 0, script errors 0, 175 s: ram_finishes_test: PASS (85 checks)
mine GREEN ram_survivor exit 0, script errors 0, 109 s: ram_survivor_test: PASS (49 checks)
mine GREEN slow_gap exit 0, script errors 0, 54 s: slow_gap_test: PASS (27 checks)
mine GREEN stop_threat exit 0, script errors 0, 243 s: stop_threat_test: PASS (48 checks)
mine GREEN taking_turns exit 0, script errors 0, 794 s: taking_turns_test: PASS (49 checks)
no-exemption RED slow_gap exit 1, script errors 0, 43 s: slow_gap_test: FAIL (1 of 27 checks)
[at a wall: holding on, the short gap] 2.00 s -> FAIL
slow_gap_test: FAIL (1 of 27 checks)
no-queue-repair RED overdue_booking exit 1, script errors 3, 1 s: overdue_booking_test: FAIL (6 of 36 checks)
SCRIPT ERROR: Invalid call. Nonexistent 'String' constructor.
          at: volley_of (res://src/combat/attack_budget.gd:421)
              [0] volley_of (res://src/combat/attack_budget.gd:421)
              [1] _stamp (res://src/combat/attack_budget.gd:290)
[60 Hz, its pack is at it: never more booked than the stage allows] 4 of 3 -> FAIL
[60 Hz, no pack, held up: never more booked than the stage allows] 4 of 3 -> FAIL
SCRIPT ERROR: Invalid call. Nonexistent 'String' constructor.
          at: volley_of (res://src/combat/attack_budget.gd:421)
              [0] volley_of (res://src/combat/attack_budget.gd:421)
              [1] _stamp (res://src/combat/attack_budget.gd:290)
[90 Hz, its pack is at it: never more booked than the stage allows] 4 of 3 -> FAIL
[90 Hz, no pack, held up: never more booked than the stage allows] 4 of 3 -> FAIL
SCRIPT ERROR: Invalid call. Nonexistent 'String' constructor.
          at: volley_of (res://src/combat/attack_budget.gd:421)
              [0] volley_of (res://src/combat/attack_budget.gd:421)
              [1] _stamp (res://src/combat/attack_budget.gd:290)
no-reach-limit RED chaser_circled--only=90 exit 1, script errors 0, 128 s: chaser_circled_test: FAIL (1 of 13 checks)
[90 Hz: round a pack at 22 m/s, chasers strike at the ball itself] 0 blows -> FAIL
chaser_circled_test: FAIL (1 of 13 checks)
old-brute-test RED chaser_lobber_plated_brute_hooker_secondary exit 1, script errors 0, 52 s: chaser_lobber_plated_brute_hooker_secondary_test: FAIL (2 of 21 checks)
[14 brute after slam commits 0.85 s 16 m HAZARD shield-charge lane] tell -1.000 s (min 0.90), lane_ok false -> FAIL
[15 baiting charge into Tier 5 destructible breaks it at Heft 1 & strips outer plate] wall intact, plates 1, popped 0, cause , stunned false -> FAIL
chaser_lobber_plated_brute_hooker_secondary_test: FAIL (2 of 21 checks)
touch-holds RED slow_gap exit 1, script errors 0, 49 s: slow_gap_test: FAIL (2 of 27 checks)
[at a wall: a ball that only touches it does not count as holding on] held true, found a place true -> FAIL
[at a wall: only touching it, the long gap] 0.60 s -> FAIL
slow_gap_test: FAIL (2 of 27 checks)
```
