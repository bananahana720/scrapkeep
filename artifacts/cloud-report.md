# suite-1224-3 on ce8eddd7d2

115 names ran. PASS 0, FAIL 114, NO VERDICT 1. No file of the game changed. Full output: `artifacts/cloud-log.txt`.

Most reds come from this VM, not from checks: the native crowd library needs GLIBC 2.43, the VM has 2.39, and the runner counts its `ERROR:` lines as red. 90 tests exited 0 with no failed check and nothing else than those lines (plus end-of-run leak lines for 3). 24 have something more.

## No verdict

- `sitting_played_run_test`: a container restart cut its first run; run once more, stopped after 5705 s.

## Every FAIL line of the load error

All 114 print these three lines:

```
ERROR: Can't open dynamic library: .../libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found
ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.
ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.
```

## FAIL with only those lines (87)

active_silo_test alpha_table_test bot_highdraft_lift_test brindle_bank_view_test brindle_crate_iron_test brindle_drop_trick_test brindle_plates_read_test brindle_reel_test build_bughunt_test build_catalogue_test build_clock_test build_codex_test build_frost_test build_projection_test build_shell_window_run_reset_test burden_parts_test call_in_test camp_answers_test cast_motion_test challenge_dials_warden_test cobalt_floor_test combat_juice_elevation_test combat_rediscovery_test contact_order_test creature_rig_test crew_mesh_reuse_test crown_spire_left_test damage_door_test damage_families_test deck_sails_test destructibles_gate_roll_test device_caps_test director_stage_packs_test dunk_charge_test ending_rid_test enemy_counters_test enemy_roster_test enemy_shader_autoregister_test flume_line_posture_test frame_smoothing_test fub_companion_paint_test harpoon_canon_test harpoon_mounted_body_line_test hotwire_k5_test hotwire_r6_test input_pad_menus_test laid_part_test look_frames_test lore_tone_satire_test menu_modules_lazy_test no_comic_words_test park_recipes_contraptions_test part_guard_test pilot_clip_runtime_lookup_test pilot_locks_test pilot_marks_test pilot_tally_asset_test pocket_line_clear_test pod_scale_test pol_ui_title_readability_test presentation_ceremony_test run_continue_jobs_test run_log_abandon_test run_log_boss_attacks_test run_resume_boss_won_test sable_set_piece_test screens_prologue_test see_through_settle_test shop_hook_stock_test sim_elements_chains_test sink_roof_test spine_run_log_test stage_beats_test still_lake_test tally_ghost_shift_test tom2_neutral_world_life_test tuning_flags_test ultimate_knobs_test w50_isaac_relics_test warden_bodies_test warden_chunks_look_test warden_names_stage_test warden_reactor_test weapon_envelope_test word_room_test world_one_rtree_test worn_part_hook_test

## FAIL with those lines and end-of-run leak lines only (3)

Leak lines read like `ERROR: N RID allocations of type ... were leaked at exit.`; the log has each.

bot_latch_arm_test damage_shown_equals_removed_test unlock_card_wait_test

## FAIL with more (24)

Causes not looked into; no run of an earlier commit to compare with.

### pack_stagger_test (exit=0 142.3s) (133 checks passed, 0 failed)
```
ERROR: Parameter "material" is null.
```
### visible_odds_test (exit=0 223.4s) (166 checks passed, 2 failed)
```
[planted lopsided: common observed 0.9990 vs shown 0.8969] tolerance 0.0137 -> FAIL
[planted lopsided: rare observed 0.0010 vs shown 0.1031] tolerance 0.0137 -> FAIL
```
### old_hole_test (exit=1 192.6s) (3 checks passed, 1 failed)
```
SCRIPT ERROR: Invalid call. Nonexistent function 'centre' in base 'Nil'.
[90 Hz: reached the hole] victory -> FAIL
```
### ui_corner_column_test (exit=1 90.5s) (3 checks passed, 6 failed)
```
[C7 a marked chip, folded, carries its credit]  -> FAIL
[C7 swollen, it still carries the credit]  -> FAIL
[C5 after the run the plate and the pill each come up, one at a time] plate [], pill [], together false, 30.01 s of 30.00 -> FAIL
[C2 the none ends inside the screen] [] -> FAIL
[C4 a two-line plate ends inside the top band] plate ends inf, band ends 126.0 -> FAIL
```
### hold_blows_test (exit=1 93.3s) (5 checks passed, 1 failed)
```
[then the crew fights again] 0 marks -> FAIL
```
### dam_first_crew_test (exit=1 48.8s) (1 checks passed, 0 failed)
```
SCRIPT ERROR: Left operand of 'is' is a previously freed instance.
```
### horde_soa_parity_test (exit=1 53.5s) (17 checks passed, 4 failed)
```
[native C++ stepper was genuinely active on Stage 1 heightfield]  -> FAIL
[native pending_acc float64 precision at 60 Hz (14 ticks)] aligned=true active=false got=0.233333333333333 want=0.233333333333333 -> FAIL
[native pending_acc float64 precision at 90 Hz (14 ticks)] aligned=true active=false got=0.155555555555556 want=0.155555555555556 -> FAIL
[native pending_acc float64 precision at 120 Hz (14 ticks)] aligned=true active=false got=0.116666666666667 want=0.116666666666667 -> FAIL
```
### first_minute_test (exit=1 141.5s) (5 checks passed, 1 failed)
```
[the pilot's first line is said after the hello and is not lost] opening { "at": 139.150000000003, "id": "sable.opening.2", "moment": "opening" }, said [{ "at": 8.29999999999999, "mood": "exchange", "text": "Moss: Packed you a spare seal. The river doesn\'t take promises." }, { "at": 121.666666666661, "mood": "exchange", "text": "Flume crew: Water you let through the dam just delivered three cooke
```
### blazing_cache_test (exit=1 43.7s) (7 checks passed, 1 failed)
```
[a roll down the incline at cruise is refused] done true, 0 cues -> FAIL
```
### cage_guest_test (exit=1 65.4s) (36 checks passed, 2 failed)
```
[isles: and the right one says thank you once, seen by the ball] [["beat_felt", {  }]] -> FAIL
[rivet: and the right one says thank you once, seen by the ball] [["beat_felt", {  }]] -> FAIL
```
### world_one_mass_k_test (exit=1 43.8s) (21 checks passed, 0 failed)
```
SCRIPT ERROR: Invalid assignment of property or key 'in_updraft' with value of type 'bool' on a base object of type 'RefCounted (Kit)'.
```
### alpha_posture_bands_test (exit=1 482.4s) (12 checks passed, 1 failed)
```
[every alpha fight broke its Warden] spillway [42.97, 46.73], reach [33.73, 71.21], reach completionist [31.8, -1.0] -> FAIL
(+ end-of-run leak lines)
```
### posture_bands_swarm_test (exit=1 385.1s) (1 checks passed, 0 failed)
```
ERROR: Solid contact /root/@Node3D@2/@CharacterBody3D@1493 (warden) shape 0 at (21.66477, 7.923491, 87.74866), 566.67 m/s, step 5109 travel (0.0, -6.296296, 0.0) m turn 0.00 deg
SCRIPT ERROR: Assertion failed.
(+ end-of-run leak lines)
```
### enemy_mag_trapper_windup_test (exit=1 49.5s) (2 checks passed, 0 failed)
```
SCRIPT ERROR: Invalid access to property or key 'position' on a base object of type 'null instance'.
```
### brindle_foundry_test (exit=1 53.1s) (47 checks passed, 1 failed)
```
[no sheet stands higher than 0.3 m on the open floor while the slag ring burns] 6 wide meshes, tallest 8.04 m (Wheel) -> FAIL
```
### tom_deep_assets_wired_test (exit=1 38.2s) (36 checks passed, 0 failed)
```
SCRIPT ERROR: Invalid access to property or key '_procedural' on a base object of type 'Node3D (machine_body.gd)'.
```
### dress_wog_fallback_test (exit=1 35.1s) (0 checks passed, 0 failed)
```
(no failing line beyond the load error; it prints its own `: FAIL` verdict and exits 1)
```
### spillway_roster_test (exit=0 43.3s) (24 checks passed, 0 failed)
```
ERROR: Parameter "material" is null.
```
### dress_wog_test (exit=1 38.6s) (0 checks passed, 0 failed)
```
(no failing line beyond the load error; it prints its own `: FAIL` verdict and exits 1)
```
### loop_coherence_test (exit=1 61.8s) (2 checks passed, 1 failed)
```
[event kinds sound] 150 bus signals, each with an event_kinds row and a sound; failing: ["boss_spoke (no sound)", "quiet_scene (no sound)", "hook_thrown_empty (no row)"] -> FAIL
```
### pack_pressure_test (exit=1 24.3s) (45 checks passed, 0 failed)
```
SCRIPT ERROR: Invalid call. Nonexistent function 'alive' in base 'RefCounted (FakeRun)'.
```
### rescue_cage_asset_test (exit=1 59.6s) (0 checks passed, 0 failed)
```
(no failing line beyond the load error; it prints its own `: FAIL` verdict and exits 1)
```
### ambient_palette_test (exit=1 2.0s) (504 checks passed, 2 failed)
```
[brindle_admiral.glb paints nothing saturated in 240 to 330 degrees] 971 colours, in band: 6e5168 hue 312, 684b60 hue 317, 6a4d63 hue 314, 6d495c hue 328, 684d62 hue 313, 724d60 hue 329, 704b5f hue 328, 221c22 hue 300 -> FAIL
[warden_mind.glb paints nothing saturated in 240 to 330 degrees] 1343 colours, in band: 221c22 hue 300 -> FAIL
```
### park_jobs_test (exit=1 7.1s) (318 checks passed, 5 failed)
```
[park_crown offers multiple jobs] 1 offered -> FAIL
[park_crown seed 0 changes the lead between parks and runs]  -> FAIL
[park_crown seed 2 changes the lead between parks and runs]  -> FAIL
[park_crown seed 4 changes the lead between parks and runs]  -> FAIL
[park_crown seed 6 changes the lead between parks and runs]  -> FAIL
```

## Notes

- `node scripts/import-stamp.mjs import` failed twice: the engine crashed (SIGABRT, segfault under gdb) at the end of the import. All 4965 import records had their outputs, so the local, untracked stamp was written with the script's own `writeImportStamp`; without it the runner runs nothing.
- A container restart stopped batch 2 once; finished names were not repeated. `stage_beats_test`, also cut off, gave its verdict on the one extra run.
- Crowd tests ran on the slower script path, so nothing here proves the native stepper. No graphics card and no music files: no judgement of picture, frame time or sound.
