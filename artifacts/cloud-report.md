import not clean (main worktree: second import pass ended with SIGABRT; all 4,939 assets of the first pass are on disk)

# Cloud report: dam night check (in progress)

The native crowd library (`horde_stepper`) did not load on this Linux (GLIBC too old); every test ran on the slower script path. A red test is run again alone at the end.

## Job 1: shop-shut test with the changed wait line (change not committed)

| test | commit | exit | checks | SCRIPT ERROR | result line |
|---|---|---|---|---|---|
| dam_shop_shut | 7a208c4979 | 0 | 93 | 0 | `dam_shop_shut_test: PASS (93 checks)` |

## Job 2: planted faults (--fixed-fps 90, commit 7a208c4979 with the job 1 line)

| # | fault | exit | SCRIPT ERROR | first FAIL line |
|---|---|---|---|---|
| 1 | at-once | 1 | 0 | `[60 Hz, gift: with a prize taken at once it waits until the wreck is gone, then takes its time] { "starts": 1.0, "stands": 1.9, "reasons": ["win"] } -> FAIL` |
| 2 | one-border | 1 | 0 | `[60 Hz, leaving: dawdling at the border moves nothing]  -> FAIL` |
| 3 | not-in-a-row | 1 | 0 | `[60 Hz, leaving: too short outside, twice, moves nothing] got [0.0, 0.0], want [1.0, 1.0] -> FAIL` |
| 4 | always-win | 1 | 0 | `[60 Hz, leaving: they come up because the ball has left] got ["win"], want ["away"] -> FAIL` |
| 5 | never-left | 1 | 0 | `[60 Hz, leaving: who stays outside finds them up] { "starts": inf, "stands": inf, "reasons": [] } -> FAIL` |
| 6 | only-near | 1 | 0 | `[60 Hz, leaving: the rack at the bend is down too] got [1.0, 0.0], want [1.0, 1.0] -> FAIL` |
| 7 | deaf-to-the-row | 1 | 0 | `[the park's row says 100 m] got [1.0, 1.0], want [1.0, 0.0] -> FAIL` |
| 8 | prizes-ignored | 1 | 0 | `[prizes, time: while the ball is by them no shop comes] [{ "starts": 0.00833333333333, "stands": 0.00833333333333, "reasons": [] }, (8.254241, -2.594952, 541.6072)] -> FA` |
| 9 | taken-ignored | 1 | 0 | `[one is taken: it comes a second later] { "starts": inf, "stands": inf, "reasons": [] } -> FAIL` |
| 10 | no-second | 1 | 0 | `[it comes 20 s after the win and no later] { "starts": 0.00833333333333, "stands": 0.9, "reasons": ["win"] } -> FAIL` |
| 11 | second-too-late | 1 | 0 | `[it comes 20 s after the win and no later] { "starts": 1.00833333333333, "stands": 1.9, "reasons": ["win"] } -> FAIL` |
| 12 | time-ignored | 1 | 0 | `[it comes 20 s after the win and no later] { "starts": 1.00833333333333, "stands": 1.9, "reasons": ["win"] } -> FAIL` |

## Job 3: dam, gate-water and big-hit tests (f29bf85295)

| test | commit | exit | checks | SCRIPT ERROR | result line |
|---|---|---|---|---|---|
| dam_ask | f29bf85295 | 0 | 115 | 0 | `dam_ask_test: PASS (115 checks)` |
| dam_asset | f29bf85295 | 0 | 11 | 0 | `dam_asset_test: PASS` |
| dam_barrel | f29bf85295 | 0 | 30 | 0 | `dam_barrel_test: PASS (30 checks)` |
| dam_cache_through | f29bf85295 | 0 | 11 | 0 | `dam_cache_through_test: PASS (11 checks)` |
| dam_camera | f29bf85295 | 0 | 367 | 0 | `dam_camera_test: PASS (367 checks)` |
| dam_contact_grace | f29bf85295 | 0 | 15 | 0 | `dam_contact_grace_test: PASS (15 checks)` |
| dam_count | f29bf85295 | 0 | 422 | 0 | `dam_count_test: PASS (422 checks)` |
| dam_dodge | f29bf85295 | 0 | 37 | 0 | `dam_dodge_test: PASS (37 checks)` |
| dam_drape_edge | f29bf85295 | 0 | 4 | 0 | `dam_drape_edge_test: PASS (4 checks)` |
| dam_fair_hits | f29bf85295 | 0 | 42 | 0 | `dam_fair_hits_test: PASS (42 checks)` |
| dam_first_crew | f29bf85295 | 0 | 65 | 17659 | `dam_first_crew_test: PASS (65 checks)` |
| dam_gate_ride | f29bf85295 | 0 | 54 | 0 | `dam_gate_ride_test: PASS (54 checks)` |
| dam_gate_roar | f29bf85295 | 0 | 5 | 0 | `dam_gate_roar_test: PASS (5 checks)` |
| dam_gate_side | f29bf85295 | 0 | 42 | 0 | `dam_gate_side_test: PASS (42 checks)` |
| dam_gate_signs | f29bf85295 | 0 | 276 | 0 | `dam_gate_signs_test: PASS (276 checks)` |
| dam_gates | f29bf85295 | 0 | 30 | 0 | `dam_gates_test: PASS (30 checks)` |
| dam_ground_marks | f29bf85295 | 0 | 48 | 0 | `dam_ground_marks_test: PASS (48 checks)` |
| dam_incline_yard | f29bf85295 | 0 | 22 | 0 | `dam_incline_yard_test: PASS (22 checks)` |
| dam_jump_release | f29bf85295 | 0 | 9 | 0 | `dam_jump_release_test: PASS (9 checks)` |
| dam_look_fence | f29bf85295 | 0 | 32 | 0 | `dam_look_fence_test: PASS (32 checks)` |
| dam_near_miss | f29bf85295 | 0 | 36 | 0 | `dam_near_miss_test: PASS (36 checks)` |
| dam_rhythm | f29bf85295 | 0 | 12 | 0 | `dam_rhythm_test: PASS (12 checks)` |
| dam_ride | f29bf85295 | 0 | 34 | 0 | `dam_ride_test: PASS (34 checks)` |
| dam_ride_clamp | f29bf85295 | 0 | 12 | 0 | `dam_ride_clamp_test: PASS (12 checks)` |
| dam_ride_dry | f29bf85295 | 0 | 6 | 0 | `dam_ride_dry_test: PASS (6 checks)` |
| dam_rim_room | f29bf85295 | 0 | 4 | 0 | `dam_rim_room_test: PASS (4 checks)` |
| dam_rush | f29bf85295 | 0 | 20 | 0 | `dam_rush_test: PASS (20 checks)` |
| dam_shop_shut | f29bf85295 | 0 | 30 | 0 | `dam_shop_shut_test: PASS (30 checks)` |
| dam_sighting | f29bf85295 | 0 | 32 | 0 | `dam_sighting_test: PASS (32 checks)` |
| dam_variety | f29bf85295 | 1 | 184 | 0 | `dam_variety_test: FAIL (1 of 184 checks)` |
| dam_warden | f29bf85295 | 0 | 132 | 0 | `dam_warden_test: PASS (132 checks)` |
| dam_wash | f29bf85295 | 0 | 99 | 0 | `dam_wash_test: PASS (99 checks)` |
| dam_water_carries | f29bf85295 | 0 | 57 | 0 | `dam_water_carries_test: PASS (57 checks)` |
| dam_way_to_yard | f29bf85295 | 0 | 15 | 0 | `dam_way_to_yard_test: PASS (15 checks)` |
| gate_water | f29bf85295 | 0 | 60 | 0 | `gate_water_test: PASS (60 checks)` |

Red: dam_first_crew


Red: dam_variety
    [park_crown's authored camp keeps its named part] [{ "id": "free_the_sheet", "activity": "enemy_camp", "site": "yard", "at": [-55.0, -172.0], "home": "alcove_anchor_crew", "pack": ["anchor_crew", "anchor_crew", "anchor_crew"], "pay": { "rarities": ["
    dam_variety_test: FAIL (1 of 184 checks)

## Job 4 (1b0cca786c)

| test | commit | exit | checks | SCRIPT ERROR | result line |
|---|---|---|---|---|---|
| dam_ride | 1b0cca786c | 0 | 34 | 0 | `dam_ride_test: PASS (34 checks)` |
| dam_ride_dry | 1b0cca786c | 0 | 6 | 0 | `dam_ride_dry_test: PASS (6 checks)` |
| dam_ride_clamp | 1b0cca786c | 0 | 12 | 0 | `dam_ride_clamp_test: PASS (12 checks)` |
| dam_gates | 1b0cca786c | 0 | 30 | 0 | `dam_gates_test: PASS (30 checks)` |
| exit_ball | 1b0cca786c | 0 | 121 | 0 | `exit_ball_test: PASS (121 checks)` |
| water_settings_live | 1b0cca786c | 0 | 13 | 0 | `water_settings_live_test: PASS (13 checks)` |
| dam_warden | 1b0cca786c | 0 | 132 | 0 | `dam_warden_test: PASS (132 checks)` |
