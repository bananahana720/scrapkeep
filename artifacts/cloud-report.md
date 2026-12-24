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
| machine_bodies | red | 124 | 400 |
| machine_pieces | green | 0 | 251 |
| enemy_clips | red | 1 | 164 |
| enemy_shader_autoregister | green | 0 | 110 |
| park_machines | green | 0 | 41 |
| impact_families | red | 1 | 52 |
| impact_roster | green | 0 | 7 |
| horde_correctness_regression | green | 0 | 56 |
| bake_warm | green | 0 | 29 |
| first_warm | green | 0 | 26 |
| first_draws | green | 0 | 28 |
| spawn_warm | green | 0 | 23 |
| look_after_warm | green | 0 | 29 |
| ink_outline | red | 0 | 37 |
| near_lens | green | 0 | 92 |
| paint_keep | green | 0 | 146 |
| spine_event_kinds | green | 0 | 1 |
| test_batch_reset | green | 0 | 48 |
| line_director | green | 0 | 16 |
| world_director | green | 0 | 7 |
| plant_unused_warden | red as wanted, planted check failed | 1 | 13 |
| plant_legacy-save | red as wanted, planted check failed | 1 | 67 |
| plant_listed-trick | red as wanted, planted check failed | 1 | 62 |
| plant_lost-page | red as wanted, planted check failed | 1 | 65 |
| plant_line-comes-straight-back | red as wanted, planted check failed | 1 | 47 |
| load-check --all | red | 1 | 1 |
| load-check --all --base d8e5eca0 (rerun) | green | 0 | 126 |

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

### machine_bodies

```
[it leans as it is held] got 25.0000001265059, want 0.0 within 1.0 -> FAIL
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

### ink_outline

```
SCRIPT ERROR: Invalid call. Nonexistent 'bool' constructor.
          at: _mounted (res://tests/ink_outline_test.gd:494)
```

### plant_unused_warden

```
[voices by reference] 1 rows whose owner does not resolve to the roster or class rows ["W99 is no blow of any Warden\'s fight"] -> FAIL
attack_rows_test: FAIL (1)
```

### plant_legacy-save

```
[legacy save compat: RunState accepts sparse legacy entrance doc] err=missing key: panels applied=false -> FAIL
[presentation listener coverage] got ["pack_offshift"], want [] -> FAIL
unit_suite_test: FAIL (2 of 1152 checks)
```

### plant_listed-trick

```
[a player without them is not shown the unlisted tricks] 83 -> FAIL
[presentation listener coverage] got ["pack_offshift"], want [] -> FAIL
unit_suite_test: FAIL (2 of 1152 checks)
```

### plant_lost-page

```
[nothing else is left out] got ["counter_ram"], want [] -> FAIL
[the page can be filled without them] got 0.98780487804878, want 1.0 -> FAIL
[presentation listener coverage] got ["pack_offshift"], want [] -> FAIL
unit_suite_test: FAIL (3 of 1152 checks)
```

### plant_line-comes-straight-back

```
[cut off before it could be read, it comes back 3 s later] got 0.1, want 3.0 within 0.15 -> FAIL
[presentation listener coverage] got ["pack_offshift"], want [] -> FAIL
unit_suite_test: FAIL (2 of 1152 checks)
```

### load-check --all

```
file:///home/user/scrapkeep/scripts/load-check.mjs:590
    if (!base) throw new Error("no common commit with a base; name one with --base <ref>");
                     ^

Error: no common commit with a base; name one with --base <ref>
    at main (file:///home/user/scrapkeep/scripts/load-check.mjs:590:22)
    at async file:///home/user/scrapkeep/scripts/load-check.mjs:620:30

Node.js v22.24.0
```

## Notes

- All five planted faults failed their named check. unit_suite is also red without a plant, so its exit code alone proves nothing there.
- machine_bodies was killed at the 400 s limit, with three other tests running; one check had already failed. It was not rerun.
- ink_outline exits 0 and prints PASS, but has a SCRIPT ERROR.
- load-check --all as written stops at once: this shallow clone has no base commit. Rerun with `--base d8e5eca0`, which still reads every script: `load check: 0 changed and 3803 using them load`.
- Not proven: pictures, sound, frame times, the native crowd library. No pull request (the worker file says none).
