# Ball tests 1: final

No game file changed. Checkout = bc543c3b (measuring scripts commit), compared with accca08. 56 tests: **47 green, 9 red**. No timeout left.

## New on the checkout (lines only it has)

- **fight_places** (same test file; identical in 2 runs): `[60 Hz, 0 m/s: waiting chasers keep apart] 2.9 m ... (least 2.3, middle 4.7) -> FAIL`. accca08 passed it at 3.7 m.
- **harpoon_rebound_cut** (test file differs; 2 runs): `SCRIPT ERROR: Invalid access to property or key 'global_position' on a base object of type 'previously freed'` at test line 143. The test still prints PASS.
- **world_momentum**: the same check fails on both, but the checkout also lists `boss/waking.gd:_hurt`, `combat/magnet_pile.gd:_carry_scrap`, `world/contraptions.gd:step`, `world/pit_props.gd:_push_clear`, `world/throw_line.gd:_physics_process` as not driven. Its test file is 129 lines shorter (331 checks, not 664).
- **bot_fairness** (same test file; one full run each): `[drain leaves F2 within 50%] planted 2.179, unplanted 5.789 -> FAIL`. `fast_tax leaves F1` fails on both (0.694 here, 0.718 there). accca08 instead fails `unplanted F2 is measured`.

## Red on both, no new failing check

- enemy_body_cues, enemy_mag_trapper_windup, tom_deep_assets_wired: same lines.
- alpha_posture_bands, run alone: `every alpha fight broke its Warden` fails on both, different times.
- pack_telegraph_record: 5 failures here, 8 there, none only here.

**Unsteady:** presentation_hitstop (reads wall time) failed on both in round 1 and passed here in round 2.

## Limits

- The native crowd library did not load (needs GLIBC 2.43), so the slower script path ran.
- Godot aborts (exit 134) when re-importing either tree; my checkout's import ended that way, without a stamp.
- accca08's first 3 imports ran out of memory. I stopped 3 test processes left over from timeouts. A hook refused copying the import cache between trees; the import script then succeeded.
- Round-one "same failing lines, 0" under a timeout means no verdict. Round two's control fight_places (exit 137) was killed, also no verdict.
- No pictures or sound checked.

## result.txt: Round 1, limit 600 s
```
mine GREEN attack_hold exit 0, script errors 0, 21 s: attack_hold_test: PASS (17 checks)
mine TIMEOUT alpha_posture_bands exit 124, script errors 0, 600 s: 
mine TIMEOUT attack_budget exit 124, script errors 0, 600 s: 
mine TIMEOUT attack_body_push exit 124, script errors 0, 600 s: 
mine TIMEOUT bot_fairness exit 124, script errors 0, 600 s: 
mine GREEN colour_meanings exit 0, script errors 0, 59 s: colour_meanings_test: PASS (140 checks)
mine GREEN combat_juice_elevation exit 0, script errors 0, 63 s: combat_juice_elevation_test: PASS (36 checks)
mine GREEN challenge_dials_stage exit 0, script errors 0, 321 s: challenge_dials_stage_test: PASS (47 checks)
mine GREEN combat_codex exit 0, script errors 0, 306 s: combat_codex_test: PASS
mine GREEN combat_ram_tint exit 0, script errors 0, 213 s: combat_ram_tint_test: PASS
mine GREEN companion_escape exit 0, script errors 0, 11 s: companion_escape_test: PASS
mine GREEN chaser_lead exit 0, script errors 0, 342 s: chaser_lead_test: PASS (22 checks)
mine GREEN destructibles_world1 exit 0, script errors 0, 29 s: destructibles_world1_test: PASS (88 checks)
mine GREEN enemy_boom_tender_asset exit 0, script errors 0, 1 s: enemy_boom_tender_asset_test: PASS
mine GREEN combat_synergy_kind exit 0, script errors 0, 49 s: combat_synergy_kind_test: PASS
mine RED enemy_body_cues exit 1, script errors 0, 52 s: enemy_body_cues_test: FAIL (3 of 27 checks)
mine GREEN enemy_counters exit 0, script errors 0, 92 s: enemy_counters_test: PASS
mine GREEN enemy_chaser_windup exit 0, script errors 0, 129 s: enemy_chaser_windup_test: PASS (48 checks)
mine GREEN enemy_kill_first_rig exit 0, script errors 0, 0 s: enemy_kill_first_rig_test: PASS (106 checks)
mine GREEN enemy_dispatcher_flush exit 0, script errors 0, 109 s: enemy_dispatcher_flush_test: PASS (16 checks)
mine GREEN enemy_foreman exit 0, script errors 0, 119 s: enemy_foreman_test: PASS (25 checks)
mine GREEN enemy_line_cutter exit 0, script errors 0, 107 s: enemy_line_cutter_test: PASS (6 checks)
mine RED enemy_mag_trapper_windup exit 1, script errors 6, 154 s: enemy_mag_trapper_windup_test: FAIL (2 of 7 checks)
mine GREEN enemy_motion exit 0, script errors 0, 99 s: enemy_motion_test: PASS (109 checks)
mine GREEN enemy_prop_crew exit 0, script errors 0, 104 s: enemy_prop_crew_test: PASS (19 checks)
mine GREEN enemy_ramp_flipper_double_snap exit 0, script errors 0, 80 s: enemy_ramp_flipper_double_snap_test: PASS (17 checks)
mine GREEN enemy_roster exit 0, script errors 0, 83 s: enemy_roster_test: PASS
mine GREEN enemy_tenacity exit 0, script errors 0, 107 s: enemy_tenacity_test: PASS
mine GREEN ground_slump_record exit 0, script errors 0, 10 s: ground_slump_record_test: PASS (1 checks)
mine GREEN exp03_swarm_bowling exit 0, script errors 0, 112 s: exp03_swarm_bowling_test: PASS (5 checks)
mine TIMEOUT crawling_ball exit 124, script errors 0, 600 s: 
mine RED harpoon_rebound_cut exit 0, script errors 1, 107 s: harpoon_rebound_cut_test: PASS
mine GREEN horde_ranks exit 0, script errors 0, 32 s: horde_ranks_test: PASS (306 checks)
mine GREEN harpoon_canon exit 0, script errors 0, 163 s: harpoon_canon_test: PASS
mine GREEN hit_stop_ticks exit 0, script errors 0, 89 s: hit_stop_ticks_test: PASS
mine GREEN kite_dive_stack exit 0, script errors 0, 92 s: kite_dive_stack_test: PASS (4 checks)
mine GREEN intro_lines exit 0, script errors 0, 98 s: intro_lines_test: PASS (80 checks)
mine GREEN landing_keeps_speed exit 0, script errors 0, 99 s: landing_keeps_speed_test: PASS (60 checks)
mine GREEN mind_approach exit 0, script errors 0, 109 s: mind_approach_test: PASS (118 checks)
mine RED fight_places exit 1, script errors 0, 599 s: fight_places_test: FAIL (1 of 15 checks)
mine RED pack_telegraph_record exit 1, script errors 0, 135 s: pack_telegraph_record_test: FAIL (5 of 276 checks)
mine GREEN pilot_signature exit 0, script errors 0, 17 s: pilot_signature_test: PASS (344 checks)
mine RED presentation_hitstop exit 1, script errors 0, 59 s: presentation_hitstop_test: FAIL (1)
mine GREEN ramp_and_boom exit 0, script errors 0, 89 s: ramp_and_boom_test: PASS (21 checks)
mine GREEN redline exit 0, script errors 0, 68 s: redline_test: PASS (42 checks, 0 failures)
mine GREEN seen_before exit 0, script errors 0, 62 s: seen_before_test: PASS (2 checks)
mine GREEN sink_smash exit 0, script errors 0, 69 s: sink_smash_test: PASS (51 checks)
mine GREEN tarn_set_piece exit 0, script errors 0, 59 s: tarn_set_piece_test: PASS (60 checks)
mine GREEN tether_motion exit 0, script errors 0, 5 s: tether_motion_test: PASS (10 checks)
mine GREEN lobber_beside exit 0, script errors 0, 560 s: lobber_beside_test: PASS (43 checks)
mine RED tom_deep_assets_wired exit 0, script errors 1, 46 s: tom_deep_assets_wired_test: PASS (50 checks)
mine GREEN w50_story_arcs exit 0, script errors 0, 6 s: w50_story_arcs_test: PASS (909 checks)
mine TIMEOUT lone_attack exit 124, script errors 0, 600 s: 
mine GREEN w45_combat_feel exit 0, script errors 0, 45 s: w45_combat_feel_test: PASS (48 checks)
mine RED world_momentum exit 1, script errors 0, 73 s: world_momentum_test: FAIL (1 of 331 checks)
mine TIMEOUT taking_turns exit 124, script errors 0, 600 s: 
control ABSENT attack_body_push
control RED enemy_body_cues exit 1, script errors 0, 290 s: enemy_body_cues_test: FAIL (3 of 27 checks)
control TIMEOUT alpha_posture_bands exit 124, script errors 0, 600 s: 
control ABSENT crawling_ball
control TIMEOUT bot_fairness exit 124, script errors 0, 600 s: 
control TIMEOUT attack_budget exit 124, script errors 0, 601 s: 
control RED enemy_mag_trapper_windup exit 1, script errors 6, 455 s: enemy_mag_trapper_windup_test: FAIL (2 of 7 checks)
control GREEN harpoon_rebound_cut exit 0, script errors 0, 276 s: harpoon_rebound_cut_test: PASS
control RED presentation_hitstop exit 1, script errors 0, 177 s: presentation_hitstop_test: FAIL (2)
control ABSENT lone_attack
control RED tom_deep_assets_wired exit 0, script errors 1, 90 s: tom_deep_assets_wired_test: PASS (50 checks)
control ABSENT taking_turns
control RED pack_telegraph_record exit 1, script errors 0, 382 s: pack_telegraph_record_test: FAIL (8 of 274 checks)
control RED world_momentum exit 1, script errors 0, 105 s: world_momentum_test: FAIL (1 of 664 checks)
control GREEN fight_places exit 0, script errors 0, 562 s: fight_places_test: PASS (15 checks)
== alpha_posture_bands: < only mine, > only control
same failing lines, 0
== attack_budget: < only mine, > only control
same failing lines, 0
== attack_body_push: < only mine, > only control
same failing lines, 0
== bot_fairness: < only mine, > only control
same failing lines, 0
== enemy_body_cues: < only mine, > only control
same failing lines, 3
== enemy_mag_trapper_windup: < only mine, > only control
same failing lines, 8
== crawling_ball: < only mine, > only control
same failing lines, 0
== harpoon_rebound_cut: < only mine, > only control
< SCRIPT ERROR: Invalid access to property or key 'global_position' on a base object of type 'previously freed'.
== fight_places: < only mine, > only control
< [60 Hz, 0 m/s: waiting chasers keep apart] 2.9 m at all but the worst tick in twenty (least 2.3, middle 4.7) -> FAIL
== pack_telegraph_record: < only mine, > only control
> [kite_drone pre-shoot is its warn] record 0.80, warn_seconds 0.90 -> FAIL
> [line_cutter pre-shoot is its warn] record 0.75, warn_seconds 0.90 -> FAIL
> [splitter_pod recovery measured] no recover in 1500 frames -> FAIL
== presentation_hitstop: < only mine, > only control
< [rapid fire capped] 30 hits in a second send 10 stops totalling 200 ms (budget 100), 90 ms clear after each true, 60 ms per 300 ms window true -> FAIL
> [rapid fire capped] 30 hits in a second send 17 stops totalling 344 ms (budget 100), 90 ms clear after each true, 60 ms per 300 ms window true -> FAIL
> [stops never stack] a 60 ms stop, a dodge tick 50 ms later and a multi-kill beat 100 ms later send 2 stop totalling 90 ms (at most 60 in any 300 ms) -> FAIL
== tom_deep_assets_wired: < only mine, > only control
same failing lines, 1
== lone_attack: < only mine, > only control
same failing lines, 0
== world_momentum: < only mine, > only control
< [every place that pushes the ball is driven here] ["boss/waking.gd:_hurt", "combat/ball_sense.gd:sense", "combat/magnet_pile.gd:_carry_scrap", "dev/heat_yard.gd:_throw", "presentation/great_fight.gd:_throw", "world/contraptions.gd:step", "world/great_ball.gd
> [every place that pushes the ball is driven here] ["combat/ball_sense.gd:sense", "dev/heat_yard.gd:_throw", "presentation/great_fight.gd:_throw", "world/great_ball.gd:_place", "world/great_bout.gd:_place", "world/great_climb.gd:_place", "world/wish_thing.gd:
== taking_turns: < only mine, > only control
same failing lines, 0
```

## result.txt: Round 2, limit 2400 s
```
mine RED alpha_posture_bands exit 1, script errors 0, 902 s: alpha_posture_bands_test: FAIL (12 of 13 checks)
mine GREEN attack_budget exit 0, script errors 0, 1801 s: attack_budget_test: PASS (25 checks)
mine RED bot_fairness exit 1, script errors 0, 2049 s: bot_fairness_test: FAIL (2 of 102 checks)
mine GREEN crawling_ball exit 0, script errors 0, 1372 s: crawling_ball_test: PASS (15 checks)
mine TIMEOUT attack_body_push exit 124, script errors 0, 2400 s: 
mine RED harpoon_rebound_cut exit 0, script errors 1, 39 s: harpoon_rebound_cut_test: PASS
mine GREEN presentation_hitstop exit 0, script errors 0, 39 s: presentation_hitstop_test: PASS
mine RED fight_places exit 1, script errors 0, 236 s: fight_places_test: FAIL (1 of 15 checks)
mine GREEN taking_turns exit 0, script errors 0, 876 s: taking_turns_test: PASS (49 checks)
mine GREEN lone_attack exit 0, script errors 0, 1124 s: lone_attack_test: PASS (8 checks)
control ABSENT attack_body_push
control RED fight_places exit 137, script errors 0, 255 s: 
control GREEN harpoon_rebound_cut exit 0, script errors 0, 259 s: harpoon_rebound_cut_test: PASS
control RED alpha_posture_bands exit 1, script errors 0, 901 s: alpha_posture_bands_test: FAIL (12 of 13 checks)
control RED bot_fairness exit 1, script errors 0, 1751 s: bot_fairness_test: FAIL (2 of 102 checks)
== alpha_posture_bands: < only mine, > only control
same failing lines, 12
== bot_fairness: < only mine, > only control
< [drain leaves F2 within 50%] planted 2.179, unplanted 5.789 -> FAIL
< [fast_tax leaves F1 within 0.15] planted 0.694, unplanted 1.0 -> FAIL
> [fast_tax leaves F1 within 0.15] planted 0.718, unplanted 1.0 -> FAIL
> [unplanted F2 is measured (hull lost at cruise and slow) and on the passing side] stop_tax 1.662, slow 149.2 hull / 442.35 s, fast 30.0 hull / 147.81 s -> FAIL
== attack_body_push: < only mine, > only control
same failing lines, 0
== harpoon_rebound_cut: < only mine, > only control
< SCRIPT ERROR: Invalid access to property or key 'global_position' on a base object of type 'previously freed'.
== fight_places: < only mine, > only control
< [60 Hz, 0 m/s: waiting chasers keep apart] 2.9 m at all but the worst tick in twenty (least 2.3, middle 4.7) -> FAIL
```

## result.txt: Alone, limit 3600 s
```
mine RED alpha_posture_bands exit 1, script errors 0, 468 s: alpha_posture_bands_test: FAIL (1 of 13 checks)
control RED alpha_posture_bands exit 1, script errors 0, 470 s: alpha_posture_bands_test: FAIL (1 of 13 checks)
== alpha_posture_bands: < only mine, > only control
< [every alpha fight broke its Warden] spillway [45.77, 62.07], reach [34.23, 51.4], reach completionist [-1.0, 20.47] -> FAIL
> [every alpha fight broke its Warden] spillway [42.97, 46.73], reach [33.73, 71.21], reach completionist [31.8, -1.0] -> FAIL
```

## result.txt: Alone, limit 3600 s
```
mine GREEN attack_body_push exit 0, script errors 0, 598 s: attack_body_push_test: PASS (139 checks)
```
