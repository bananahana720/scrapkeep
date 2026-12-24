import not clean (second pass SIGABRT in both trees; 4964 imported assets in each). Run still going.

control GREEN chaser_lobber_plated_brute_hooker_secondary exit 0, script errors 0, 51 s: chaser_lobber_plated_brute_hooker_secondary_test: PASS (21 checks)
mine GREEN chaser_circled--only=60 exit 0, script errors 0, 100 s: chaser_circled_test: PASS (13 checks)
mine GREEN chaser_circled--only=90 exit 0, script errors 0, 116 s: chaser_circled_test: PASS (13 checks)
mine RED chaser_lobber_plated_brute_hooker_secondary exit 1, script errors 0, 58 s: chaser_lobber_plated_brute_hooker_secondary_test: FAIL (2 of 21 checks)
[14 brute after slam commits 0.85 s 16 m HAZARD shield-charge lane] tell -1.000 s (min 0.90), lane_ok true -> FAIL
[15 baiting charge into Tier 5 destructible breaks it at Heft 1 & strips outer plate] wall intact, plates 1, popped 0, cause , stunned false -> FAIL
chaser_lobber_plated_brute_hooker_secondary_test: FAIL (2 of 21 checks)
mine GREEN harpoon_rebound_cut exit 0, script errors 0, 45 s: harpoon_rebound_cut_test: PASS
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
mine GREEN slow_gap exit 0, script errors 0, 54 s: slow_gap_test: PASS (27 checks)
mine GREEN stop_threat exit 0, script errors 0, 243 s: stop_threat_test: PASS (48 checks)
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
old-brute-test RED chaser_lobber_plated_brute_hooker_secondary exit 1, script errors 0, 52 s: chaser_lobber_plated_brute_hooker_secondary_test: FAIL (2 of 21 checks)
[14 brute after slam commits 0.85 s 16 m HAZARD shield-charge lane] tell -1.000 s (min 0.90), lane_ok false -> FAIL
[15 baiting charge into Tier 5 destructible breaks it at Heft 1 & strips outer plate] wall intact, plates 1, popped 0, cause , stunned false -> FAIL
chaser_lobber_plated_brute_hooker_secondary_test: FAIL (2 of 21 checks)
touch-holds RED slow_gap exit 1, script errors 0, 49 s: slow_gap_test: FAIL (2 of 27 checks)
[at a wall: a ball that only touches it does not count as holding on] held true, found a place true -> FAIL
[at a wall: only touching it, the long gap] 0.60 s -> FAIL
slow_gap_test: FAIL (2 of 27 checks)
