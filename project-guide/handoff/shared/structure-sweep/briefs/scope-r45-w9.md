# Scope of unit W9, round 45

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** W9: one apply_swap (LEAD-187), scoped at integration tip 76d7704ab

**Why.** At 76d7704ab the same eight-line apply_swap body appears three times: src/world/map_dig.gd:116, src/world/map_gorge.gd:532 and tests/doubles/map_probe_floors.gd:38. Each file declares its own `var swaps := {}` and its own `const GroundProfiles` only to feed that body. world.gd tells a map with swaps from one without by a field-presence check, not has_method: `if "swaps" in m:` at world.gd:274, guarding `for id in m.swaps: m.apply_swap(id, false)` at :275-276. world.gd's other caller, `_swap` at :859, calls `m.apply_swap(id, true)` with no guard at all. git grep for `has_method\("apply_swap"` finds 0 hits, so no has_method guard exists anywhere.

The fix that leaves the least code is to give stage_map.gd one `var swaps := {}`, one `const GroundProfiles`, and the body itself. Maps without swaps then loop over an empty dictionary and do nothing, and the "swaps" in guards become always true. Every map that reaches world.gd is a stage_map subclass: tests swap in only ParkMap, its subclasses and map_net_deck_double (which extends map_spillway), and no terrain double defines use(), so world._on_stage_entered always runs on the real terrain.gd. Rough net change is about minus 40 lines and plus 14.

OverlayMap (event_ground.gd:50, which extends ParkMap, which extends stage_map) keeps its own apply_swap. Its entries have a different shape (body, home, before, before_home, hidden) and it calls moved(), so it is a real override, not a copy. It must still drop its own `var swaps := {}` at :52, because a duplicate member of the parent class is a parse error. prepare_overlay's property copy (event_ground.gd:474) will now also copy the source ParkMap's empty swaps onto the new OverlayMap, which is harmless because OverlayMap's swaps starts empty anyway.

Neither the shared files nor the lint lists change size: stage_map.gd is not in any loop, and ground_profiles.gd loads nothing.

**Files it would change.**
- sketches/core-loop/src/world/stage_map.gd
- sketches/core-loop/src/world/map_gorge.gd
- sketches/core-loop/src/world/map_dig.gd
- sketches/core-loop/src/world/events/event_ground.gd
- sketches/core-loop/src/world/world.gd
- sketches/core-loop/tests/doubles/map_probe_floors.gd
- sketches/core-loop/tests/park_events_ancient_test.gd
- sketches/core-loop/tests/park_park_flume_test.gd
- sketches/core-loop/tests/restart_parity_worlds_test.gd
- sketches/core-loop/tests/probe_dig_floor_drop_test.gd

**Searches it ran.**
- git grep -n -P 'apply_swap|swaps' 76d7704ab -- sketches/core-loop/src sketches/core-loop/tests sketches/core-loop/tools: 74 files, mostly the unrelated relic/part `swaps` (part_mutations.gd 11, w45_*/w50_* tests, blender .py).
- git grep -n -P 'apply_swap' 76d7704ab -- sketches/core-loop: 17 lines in 11 files. The definitions are map_dig.gd:116, map_gorge.gd:532, map_probe_floors.gd:38 and event_ground.gd:59 (OverlayMap). The calls are world.gd:276 and :859, map_gorge.gd:529, map_probe_floors.gd:53, event_ground.gd:654 and :665, dig_zone_test.gd:111 and :126, and dig_deep_zone_test.gd:123 and :139. Three are comments: park_natural_projection_test.gd:137, probe_dig_floor_drop_test.gd:5 and tools/blender/park/isle_ride_pieces.py:14. Outside the sketch, docs/decisions.tsv:223 is a dated record and is left alone.
- git grep -n -P 'has_method\("apply_swap"|"swaps" in|\.swaps\b|get\("swaps"\)': 0 has_method guards. 4 `"swaps" in` guards: world.gd:274, park_events_ancient_test.gd:155, park_park_flume_test.gd:489 and restart_parity_worlds_test.gd:97. The other .swaps reads are in event_ground.gd, natural.gd and natural/park tests, on OverlayMap entries.
- git grep -n -P 'var swaps\b|const GroundProfiles\b|func apply_swap': swaps members exist only in map_dig:23, map_gorge:63, map_probe_floors:9 and event_ground:52 (OverlayMap). GroundProfiles consts are in event_ground:7, map_dig:4, map_gorge:4, map_probe_floors:3, dig_fx_test:11 and stage_gate_sweep_test:6. The last two are not map subclasses.
- git grep for subclasses of stage_map.gd: map_dig, map_gorge, map_highdraft, map_spillway, park/park_map, plus map_dig_deep (of map_dig), map_reach (of map_gorge), map_highdraft_crown, map_net_deck_double, OverlayMap (event_ground:51) and FixtureMap (park_natural_test:65). None of the others declares swaps, apply_swap or GroundProfiles (0 hits).
- git grep -n -P 'func use\(' -- tests tools: 0 hits, so no terrain double drives world._on_stage_entered. Maps injected through terrain.maps (bot_fairness_world_test:54, hazards_hit_everyone_test:166, park_events_industrial_test:66, park_natural_test:130, perch_ahead_test:197, telegraph_ground_batch_test:162, pocket_*_test, park_warden_wiring_test:271, net_deck_fall_test:43) are all ParkMap, OverlayMap or a map_spillway subclass.
- git grep -n -P 'get_property_list\(\)': the map-related ones are event_ground.gd:474 (the OverlayMap copy), menu_ready_ahead_test.gd:67 (compares two fresh park maps; {} equals {}), perch_ahead_test.gd:192 and telegraph_ground_batch_test.gd:157 (copy onto OverlayMap). Behaviour is unchanged in all of them.
- Baseline (scripts/sketch-lint.baseline.json, 112 L16 keys): only L16 event_ground.gd and two L20 rows name W9 files (event_ground->palette_materials and stage_map->palette_materials). W9 changes neither.
- Loop graph: I archived scripts and src into scratchpad/w9src and called buildScriptGraph plus stronglyConnectedComponents from scripts/sketch-lint.mjs. Result: 6 loops, 112 files, matching the 112 L16 keys. event_ground.gd's only in-loop edge is park_map.gd. Cutting it would remove event_ground.gd and events/fleet.gd from loops (112 to 110). Cutting park_map->activities alone removes 0 files, as does cutting activities->natural alone. Cutting all three of park_map's in-loop edges (activities, stage_locks, park_schema) removes bay.gd, ancient.gd, event_ground.gd, fleet.gd, park_map.gd and scatter.gd.
- Other units: origin/entropy/t14-test-gaps (9fa200a2e) changes 12 files: stand-ins-receipt.mjs, the baseline (one lamp_swarm _painted row), lamp_swarm.gd, six tests, display_owner_case.gd and test_batch_driver.gd. None is a W9 file. V6 is not pushed. Its brief and scope (r44-v6.md, scope-r44-v6.md) name stage_map.gd only to say it declares none of V6's new names, and terrain.gd only as a P3 file left alone. No shared file.
- KNOWN-FAILING.tsv: none of the focused tests below is listed.

**Parts.**
- **1. One home in stage_map.gd.** Add `const GroundProfiles := preload("res://src/world/ground_profiles.gd")` beside the Palette consts. Add `var swaps := {}` beside the other fields. Add `func apply_swap(id: String, changed: bool) -> void`, moving the eight-line body word for word from map_gorge.gd:532-543: the has() return, then the after loop and the before loop that park through GroundProfiles.parked and set visible. ground_profiles.gd extends RefCounted and loads nothing, so this adds no cycle and no layer rule.
- **2. Delete the three copies (same commit).** map_gorge.gd: delete `const GroundProfiles` (:4), since the inherited const serves its other 14 uses at :98-511; delete `var swaps := {}` (:63) and func apply_swap (:532-543). `_swaps()` keeps assigning swaps and calling apply_swap(id, false) at :529, now through the base. map_dig.gd: delete const GroundProfiles (:4, only used inside apply_swap), `var swaps := {}` (:23) and apply_swap (:116-126); build_props keeps assigning swaps at :103 and :113. tests/doubles/map_probe_floors.gd: delete the const (:3), `var swaps` (:9) and apply_swap (:38-48); build_props and refresh() stay. map_dig_deep.gd and map_reach.gd inherit with no edit.
- **3. OverlayMap drops its duplicate member.** event_ground.gd: delete `var swaps := {}` at :52 inside class OverlayMap, which now inherits it through ParkMap and stage_map. Keep OverlayMap.apply_swap (:59-73) as an override, because its entries have a different shape and it calls moved(). The outer `const GroundProfiles` (:7) stays; the rest of event_ground.gd still uses it.
- **4. Delete the guards that are now dead (same commit).** world.gd:274-276: delete `if "swaps" in m:` and dedent its loop: `for id in m.swaps: m.apply_swap(id, false)`. world.gd:859 (_swap) is unguarded and stays as it is. The same check is also dead in three tests, which assert nothing different without it: park_events_ancient_test.gd:155-156 becomes `entry = terrain.map().swaps.get(swap, {})`; park_park_flume_test.gd:489 becomes `map.swaps.get("trestle_ramp", {})`; restart_parity_worlds_test.gd:97 becomes `if m.swaps.has(id):`. The writer should say in the PR text that no check or expected value moved.
- **5. Stale comment.** probe_dig_floor_drop_test.gd:5 says `map_gorge.gd apply_swap`. Change it to `stage_map.gd apply_swap`: this edits an existing description, it adds no comment. Leave park_natural_projection_test.gd:137, isle_ride_pieces.py:14 (still true of OverlayMap) and docs/decisions.tsv:223 (a dated record).
- **6. Second half of the row: event_ground.gd on the L16 list (leave).** Leave it out of W9. The loop edge is `OverlayMap extends ParkMap`, which is the event_ground->park_map edge; event_ground.gd has no other edge into a loop. Cutting it would shrink the L16 baseline by 2 keys: sketches/core-loop/src/world/events/event_ground.gd and sketches/core-loop/src/world/events/fleet.gd. But OverlayMap copies every ParkMap field (event_ground.gd:474) and is read as a ParkMap (current.park, ParkMap.footprint_contains, `is OverlayMap` in terrain.gd:436 and :648 and in natural.gd:713, typed in ancient.gd:9 and industrial.gd:27), so cutting it is a redesign of the overlay map, not a dedupe. park_map.gd's own edges into the loop (activities.gd for RULES at :83, stage_locks.gd, park_schema.gd) keep park_map.gd and natural.gd in the loop either way. Cutting all three would remove 6 files (bay, ancient, event_ground, fleet, park_map, scatter). That is its own unit: move activities.RULES's ring data to a leaf and cut the stage_locks and park_schema edges. Suggest adding it as a new pool row.

**Left, with reasons.**
- OverlayMap.apply_swap in event_ground.gd: a real override with a different entry shape and the moved() callback, not a copy.
- The L16 half of LEAD-187: event_ground->park_map is OverlayMap's inheritance, and cutting it means redesigning the overlay map. It would shrink L16 by event_ground.gd and fleet.gd. Make it a separate pool row or unit.
- No new source-scan guard (for example 'exactly two func apply_swap in src'): it would add a test case for a duplicate that the base method already prevents. Existing tests already pin the behaviour: dig_zone, dig_deep_zone, breach_plate, stage_terrain_events (cave_in seal and plug), probe_dig_floor_drop and restart_parity_worlds.
- docs/decisions.tsv:223 (dated record) and the comments at tools/blender/park/isle_ride_pieces.py:14 and park_natural_projection_test.gd:137, which are still accurate.
- scripts/sketch-lint.baseline.json: no entry changes.

**Done looks like.** One commit on top of the stage tip that V6 and T14 have landed on, or on 76d7704ab if they have not. In it, stage_map.gd holds the only plain apply_swap, plus `var swaps := {}` and `const GroundProfiles`. map_gorge.gd, map_dig.gd and tests/doubles/map_probe_floors.gd no longer declare apply_swap, swaps or GroundProfiles. OverlayMap no longer declares swaps but keeps its override.

`git grep -n -P 'func apply_swap'` under sketches/core-loop returns exactly 2 hits (stage_map.gd and event_ground.gd). `git grep -n -P '"swaps" in'` under sketches/core-loop returns 0 hits.

No test expectation changes. No L16 or L20 baseline entry is added. The plain `npm run sketch:fast -- --base origin/entropy/gate` and `npm run sketch:lint` are green. The PR text says that a base field plus a base method was chosen over keeping the duck-typed `"swaps" in` guard, and over a static helper on ground_profiles.gd that every map would still have to wrap.

**Focused tests.**
- dig_zone_test
- dig_deep_zone_test
- probe_dig_floor_drop_test
- breach_plate_test
- stage_terrain_events_test
- stage_gate_sweep_test
- restart_parity_worlds_test
- park_events_ancient_test
- park_park_flume_test
- natural_marks_planned_test
- park_natural_projection_test
- park_fin_chute_hide_test
- perch_ahead_test
- telegraph_ground_batch_test
- menu_ready_ahead_test
- park_natural_test

**Risks.**
- GDScript rejects a child member that repeats a parent member. If any of the deletions in parts 2 and 3 is missed, the script fails to parse and every map test goes red. The plan deletes the const in map_gorge.gd too, so whether constants also count does not matter.
- Paths where a map has no swaps change from a call that would have crashed into a quiet no-op: world._swap on a ParkMap that is not an OverlayMap. No test or play path reaches that today; nothing observable changes on the paths that run.
- prepare_overlay (event_ground.gd:474) now also copies the source ParkMap's empty swaps dictionary onto the new OverlayMap. That has no effect because the OverlayMap's swaps starts as {}. If prepare_overlay were ever handed a gorge or dig map, it would now copy their swaps entries too, but it reads current.park, so only park maps reach it.
- Rule 1's wording ('a test may change only to call the new owner') could be read against the three test guard edits in part 4. They are optional: dropping them leaves dead but harmless checks. If the reviewer objects, revert those three lines and keep only the world.gd guard deletion, which is in src.

**Not settled.**
- I did not run Godot to confirm parse behaviour. The plan does not depend on whether a constant in a child that repeats one in the parent is an error, because it deletes those consts either way.
- V6 is not pushed, so I could not diff it. Its brief and scope do not name stage_map.gd, the map files, world.gd or event_ground.gd except to say stage_map.gd has no name collisions, so I expect no shared file.
- Overlap with the other four candidates: none at the file level. C15 is src/combat and src/boss; G33 is scripts/sketch-fast.mjs, scripts/ci/affected.mjs, the pre-push hook and sketch-lint.mjs; S10 is tools/*, stake_devices.gd, highdraft_scenery.gd and world_fx.gd; B10 is tools/bot_driver.gd. T14's pushed head 9fa200a2e touches none of W9's files either. W9 can land in any order relative to them, including after V6 and T14.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- None that break the plan. The scope's searches missed 10 test terrain classes written as `class X extends "res://src/world/terrain.gd":`, because its extends search did not match that one-line form. They are dig_zone_test.gd:26, dig_deep_zone_test.gd:30, dig_scenery_test.gd:36, probe_dig_floor_drop_test.gd:20, and highdraft_crown_zone/lift/materials/scenery/tone/zone_test ProbeTerrain. All of them inherit the real use() and add only stage_map subclasses (DigMap, DeepMap, ProbeMap, Highdraft, Crown), so world.gd:274-276 stays safe without the guard. I checked them with `git grep -n -P 'class\s+\w+\s+extends\s+'`, which gave about 120 lines, and filtered them for map and terrain.
- The terrain fakes that extend RefCounted (FakeTerrain or Terrain in park_events_ancient, park_events_fleet, park_events_industrial, park_weather, dig_highdraft_events, wayfinding_rows, site_markers, conduit_cable, cracked_cache and others) have no use(). So none of them can reach world._on_stage_entered. `git grep -n -P 'func use\('` gave 2 hits: dev_lens.gd:71, which is unrelated, and terrain.gd:306. The fakes in park_events_ancient_test (:122-125) and park_park_flume_test hold a real ParkMap or OverlayMap. That makes the three test guard edits in part 4 safe if they are kept.
- world._swap has callers that the scope did not list, all on paths that already have swaps: world.gd:554 (a terrain_swap fact from terrain_event.gd:105, the legacy cave_in and impact events), world.gd:634 (breach.slam on dig maps) and stage_gate_sweep_test.gd:78-79. None of them changes.

**Claims in the scope that are wrong.**
- Risk 3 says that prepare_overlay, if it were handed a gorge or dig map, would now copy that map's swaps entries. It already does that today. OverlayMap declares `var swaps` at event_ground.gd:52, so `overlay_map.set("swaps", ...)` at :477 already writes a gorge or dig map's swaps. The only new effect is that a plain ParkMap's empty {} is copied, which does nothing.
- Part 5 calls its rewording of probe_dig_floor_drop_test.gd:5 ('map_gorge.gd apply_swap' changed to 'stage_map.gd apply_swap') an edit that adds no comment. The diff still shows it as an added comment line. The coordinator's added-comments.mjs step (STRUCTURE-SWEEP, 'How a unit runs', step 3) judges every added comment line, and hard limit 5 forbids adding a comment that explains code. The existing words stay true, because map_gorge.gd still answers apply_swap through inheritance. Leave the line as it is.
- Small: the scope says that no terrain double drives world._on_stage_entered. That holds only for doubles that define their own use(). Ten test terrain classes inherit the real use() (see missed_callers). This is safe, but the scope's evidence does not show it.
- Everything else checks out at 76d7704ab. The apply_swap grep gives 17 lines in 11 files, matching the scope. The definitions are at map_dig.gd:116, map_gorge.gd:532, map_probe_floors.gd:38 and event_ground.gd:59. The guard is at world.gd:274-276, and _swap at :859 has none. There are 0 has_method("apply_swap") guards and 4 `"swaps" in` guards (world.gd:274, park_events_ancient_test:155, park_park_flume_test:489, restart_parity_worlds_test:97). The only declarations of swaps, GroundProfiles and apply_swap on a map are in map_dig, map_gorge, map_probe_floors and OverlayMap. No other subclass uses any of those names (git grep -w over park_map, map_spillway, map_highdraft, map_highdraft_crown, map_reach, map_dig_deep, map_net_deck_double and park_natural_test FixtureMap gave 0 hits). map_gorge.gd has 17 GroundProfiles hits (1 const, 2 in apply_swap, 14 other). map_dig.gd and map_probe_floors.gd have 3 each (1 const, 2 in apply_swap). Nothing reads `X.GroundProfiles` through a map script (0 hits). ground_profiles.gd extends RefCounted and loads nothing.

**Overlap with the unit in flight.**
- T14 (origin/entropy/t14-test-gaps at 9fa200a2e, 12 files: stand-ins-receipt.mjs, sketch-lint.baseline.json, lamp_swarm.gd, dig_combat/hero_warden_assets/matchup_lab/pilot_reactions/prim_census/priority_proof/warden_reactor_asset tests, unit/display_owner_case.gd, test_batch_driver.gd) shares no file with W9.
- V6 is not pushed. r44-v6.md and scope-r44-v6.md name no W9 file: the only world-related file they name is tests/unit/world_reach_ins_case.gd, and it pins nothing about swap, stage_map, map_dig, probe_floors or GroundProfiles (0 hits). W9 can land after both, or before them.
- The other candidates of the round share nothing with W9. C15 is src/combat and src/boss, and no W9 file loads res://src/boss/. G33 is scripts/sketch-fast.mjs, scripts/ci/affected.mjs, the pre-push hook and sketch-lint.mjs. W9 changes no script and no baseline entry, and the only sketch-lint.mjs pin on a W9 file, map_gorge.gd in the landmark sites table at :301, is about landmarks, not swaps. S10 is tools/* plus stake_devices.gd, highdraft_scenery.gd and world_fx.gd; world.gd:448 already uses ctx.audio(). B10 is tools/bot_driver.gd. No order is needed.

**The plan the check recommends.** Keep the scope's plan, src parts 1 to 4, with two cuts.

(a) Leave probe_dig_floor_drop_test.gd:5 as it is. Rewording it creates an added comment line for the comment judge to review, and the existing words stay true.

(b) Leave the three test guards alone: park_events_ancient_test:155, park_park_flume_test:489 and restart_parity_worlds_test:97. Hard limit 1 says a test may change only to call the new owner, and these lines do not need to change. They become checks that are always true but harmless, and they still give the same results. Each one reads a real ParkMap or OverlayMap. If the Gate prefers the smaller code, a reviewer can ask for them as a note later.

That leaves the src-side diff as the whole unit: stage_map.gd, map_gorge.gd, map_dig.gd, tests/doubles/map_probe_floors.gd, event_ground.gd (only the `var swaps := {}` line at :52) and world.gd:274-276. Nothing smaller is possible. A static helper on ground_profiles.gd would still need a wrapper in each map, and dropping only the world.gd guard would leave three copies. Splitting the L16 half into a separate unit is right: event_ground goes into a loop through OverlayMap extends ParkMap, so taking it out means redesigning the overlay map.

**What the brief must carry.**
- The base method must have exactly this signature: `func apply_swap(id: String, changed: bool) -> void`. OverlayMap.apply_swap at event_ground.gd:59 overrides it, and GDScript 4 rejects an override whose signature does not match.
- Delete all three declarations in each of map_gorge.gd, map_dig.gd and tests/doubles/map_probe_floors.gd in the same commit: `const GroundProfiles`, `var swaps := {}` and `func apply_swap`. Also delete `var swaps := {}` at event_ground.gd:52. A child that declares a member its parent already has fails to parse, and every map test goes red. Keep the outer `const GroundProfiles` at event_ground.gd:7, because it belongs to the outer script, not to OverlayMap, and the static functions in that file use it.
- Do not edit probe_dig_floor_drop_test.gd:5, park_natural_projection_test.gd:137, tools/blender/park/isle_ride_pieces.py:14 or docs/decisions.tsv:223 (a dated record). Rewording a comment counts as an added comment line.
- Leave the three test `"swaps" in` guards (park_events_ancient_test:155, park_park_flume_test:489, restart_parity_worlds_test:97) unchanged. In the PR text, say that they are now always true and that their results do not change.
- In the PR text: world._swap (world.gd:859) on a park map that is not an OverlayMap changes from a script error into a quiet no-op. No test or play path reaches it today. Also say that prepare_overlay (event_ground.gd:474) now copies an empty `swaps` from the source ParkMap; it already copied swaps from any source map that had them.
- Add these tests to the focused list: breach_attack_test, bot_dig_breach_test, dig_fx_test, dig_scenery_test, highdraft_zone_test, park_over_greybox_test and stage_entry_budget_test. Highdraft maps gain an empty swaps, and the breach and dig paths call _swap. Run every focused test in one `npm run sketch:fast -- --base <tip> --test ... --base-check` call, then the plain `npm run sketch:fast -- --base origin/entropy/gate` and `npm run sketch:lint`.
- Done checks: under sketches/core-loop, `git grep -n -P 'func apply_swap'` gives exactly 2 hits (stage_map.gd and event_ground.gd). `git grep -n -P '^\s*var swaps\b'` gives 1 hit (stage_map.gd). `git grep -n -P '"swaps" in m:'` gives 0 hits in src. scripts/sketch-lint.baseline.json is unchanged.
- Base: start from the gate tip that already has V6 and T14 if they have landed, otherwise from 76d7704ab. Neither shares a file with W9.
