import not clean

# Cloud worker: run-at-work, commit d8e5eca0

Import: second pass crashed (SIGABRT), no stamp written. The native horde_stepper library does not load here (needs GLIBC_2.43), so crowd tests ran on the slower script path. No game file changed.

| test | result | exit | s |
|---|---|---|---|
| attack_rows | green | 0 | 6 |
| unit_suite | red | 1 | 46 |
| camp_work | green | 0 | 303 |
| wreck_pose | green | 0 | 141 |
| off_shift | green | 0 | 214 |
| enemy_camps | green | 0 | 100 |
| death_warm | green | 0 | 35 |
| tom2_mob_animations | green | 0 | 103 |
| sound_twins | red | 1 | 27 |
| content_registry_reach | green | 0 | 7 |
| leader_debris | green | 0 | 164 |
| machine_pieces | green | 0 | 251 |
| enemy_clips | red | 1 | 164 |
| enemy_shader_autoregister | green | 0 | 110 |
| park_machines | green | 0 | 41 |
| impact_families | red | 1 | 52 |
| impact_roster | green | 0 | 7 |
| horde_correctness_regression | green | 0 | 56 |
| bake_warm | green | 0 | 29 |
| first_warm | green | 0 | 26 |

Not finished yet: machine_bodies, first_draws, spawn_warm, look_after_warm, ink_outline, near_lens, paint_keep, spine_event_kinds, test_batch_reset, line_director, world_director, plant_unused_warden, plant_legacy-save, plant_listed-trick, plant_lost-page, plant_line-comes-straight-back

## Failing lines

### unit_suite

```
[presentation listener coverage] got ["pack_offshift"], want [] -> FAIL
unit_suite_test: FAIL (1 of 1152 checks)
```

### sound_twins

```
[every fact is classified, every twin holds and every world 1 fact is traced] got ["fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"], want [] -> FAIL
[the kinds add up to the facts] got 772, want 774 -> FAIL
[planted: a new fact with no row is caught] ["fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified", "fact planted:new_warning (cue planted_cue) is not classified"] -> FAIL
[planted: a warning of the Waking from a new place is caught] ["fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified", "fact tele@waking.gd:planted:waking_planted (cue boss_telegraph) is not classified"] -> FAIL
[planted: a wrong sound at tele@waking.gd:_cue:waking_ is caught] ["tele@waking.gd:_cue:waking_ now plays clank, the row says boss_telegraph", "fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"] -> FAIL
[planted: a wrong sound at bank:seal_ratchet is caught] ["bank:seal_ratchet now plays clank, the row says seal_ratchet", "fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"] -> FAIL
[planted: a second use of a cue that already has a row is caught] ["fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified", "fact planted:second_use (cue klaxon) is not classified"] -> FAIL
[planted: an open row past the pin is caught] ["fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified", "6 open rows, pinned at 5"] -> FAIL
[planted: an open row whose function does not hold the call is caught] ["open row planted:new_warning: function toast_kind in res://src/ui/hud.gd has no line with \"this call is not in that function\"", "fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"] -> FAIL
[planted: a twin whose script is missing is caught] ["twin for [\"planted:new_warning\"]: script res://src/ui/not_a_script.gd does not exist", "fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"] -> FAIL
[planted: a twin whose function is gone is caught] ["twin for [\"planted:new_warning\"]: res://src/ui/hud.gd has no function this_function_was_deleted", "fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"] -> FAIL
[planted: a weak token that is only a declaration is caught] ["twin for [\"planted:new_warning\"]: res://src/ui/hud.gd function toast_kinds has no code line with \"var out: Array[String] = []\" (a declaration, a comment or another function does not count)", "fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"] -> FAIL
[planted: a token that sits in another function is caught] ["twin for [\"planted:new_warning\"]: res://src/ui/hud.gd function toast_kind has no code line with \"_status.set_status(tbl.local(run.stage)\" (a declaration, a comment or another function does not count)", "fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"] -> FAIL
[planted: a token too short to point at anything is caught] ["twin for [\"planted:new_warning\"]: token \"toast(\" is too short to point at a drawing call", "fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"] -> FAIL
[planted: a token that is a signal hookup is caught] ["twin for [\"planted:new_warning\"]: token \"game.events.threat_rose.connect(\" is a signal hookup, not the drawing line", "fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"] -> FAIL
[planted: a toast the HUD does not show is caught] ["twin for [\"planted:new_warning\"]: the HUD does not toast event_started", "fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"] -> FAIL
[planted: a world 1 fact that is not traced is caught] ["world 1 fact planted:new_warning (act) is not traced", "fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"] -> FAIL
[planted: a real twin for the new fact passes] got ["fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified"], want [] -> FAIL
[planted: more untraced rows than the pin is caught] ["fact ROWS:pack_idle (cue scrap_tick) is not classified", "fact ROWS:pack_work (cue ui_tick) is not classified", "296 untraced rows, pinned at most 0"] -> FAIL
sound_twins_test: FAIL (19 of 23 checks)
```

### enemy_clips

```
[seated clip enemy skips double WindupPoses transform] clips=true wound=false tilted=false -> FAIL
enemy_clips_test: FAIL (1 of 380 checks)
```

### impact_families

```
[the Warden sheds its own collar on a posture break]  -> FAIL
[the falling roof keeps its warning while the crew sheds its tools]  -> FAIL
impact_families_test: FAIL (2 of 47 checks)
```
