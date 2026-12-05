This scope was written in round 67 at `aeb4f4105`, before unit C32 landed (`dd347e285`: `SpecialCues.break_moment(special, enemy)` now owns the break cue and `special_broken` in `audio.gd` asks it). C34 was held until C32 landed and now starts in round 68; where this page and the round-68 tip differ, the tip wins.

# Scope of unit C34, round 67

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C34: Build, combat and world play sounds through one route and build no audio player of their own (lead SOUND-03, with BMB-02's scrap_field remainder)

**Why.** Eight sound pairs on the L20 baseline point upward, and three raw AudioStreamPlayer3D builds sit in lower layers. With the tests left unchanged, one session can drop 5 of the 8 pairs (projectile, prop_crew, activities, stake_devices, world fleet) and 2 of the 3 raw builds (projectile, activities), and move the three lead constants to the gameplay code that owns them. The other three pairs cannot move without changing a test, so this slice leaves them:
(a) jolt_layer.gd. positional_cue_levels_test builds a JoltLayer with no game (`unit.setup(null, null, fixture, Callable(), 1.0, {"kind": "jolt_layer"})`) and expects `_presence`, `_cue(part)` and `_die()` to add players. Any ctx or game route gives silence there.
(b) rubble_fall.gd. foley_audio_test builds a RubbleFall on its own and expects Foley_cave_in_rumble and Foley_cave_in_debris, plus the land_lead timing.
(c) scrap_field.gd. scrap_pickup_asset_test hashes the source text from `func lay_out(` to `func _add(at:` into LOGIC_SHA, and drop_panel with its chime block sits at line 344, inside that span. ScrapField also holds no ctx.
The S9 route needs public calls on audio.gd, which has none for positional sound today (play_at is 2D with a distance trim). So C34 needs a small addition to audio.gd and should land after C32.

**Files it would change.**
- sketches/core-loop/src/presentation/audio.gd
- sketches/core-loop/src/presentation/foley_audio.gd
- sketches/core-loop/src/presentation/sound_twins.gd
- sketches/core-loop/src/combat/projectile.gd
- sketches/core-loop/src/combat/prop_crew.gd
- sketches/core-loop/src/combat/jolt_layer.gd
- sketches/core-loop/src/world/activities.gd
- sketches/core-loop/src/world/stake_devices.gd
- sketches/core-loop/src/world/events/fleet.gd
- sketches/core-loop/tests/dig_highdraft_events_test.gd
- scripts/sketch-lint.baseline.json

**Searches it ran.**
- git show TIP:scripts/sketch-lint.baseline.json, L20 list: 8 sound pairs: scrap_field->sfx_bank, projectile->sfx_bank, jolt_layer->foley_audio, prop_crew->foley_audio, activities->sfx_bank, stake_devices->sfx_bank, events/fleet->foley_audio, events/rubble_fall->foley_audio. `git grep -c -P '"sketches/core-loop/src/(build|combat|world)/.* -> sketches/core-loop/src/presentation/(foley_audio|sfx_bank)\.gd"' TIP -- scripts/sketch-lint.baseline.json` printed 8.
- `git grep -c -P '\b(FoleyAudio|SfxBank)\b' TIP -- <the 8 files>`: scrap_field 3, jolt_layer 5, projectile 3, prop_crew 3, activities 3, events/fleet 6, events/rubble_fall 3, stake_devices 2.
- `git grep -n -P 'AudioStreamPlayer3D\.new\(' TIP -- src/{core,build,combat,world,movement,boss}`: 3 hits, scrap_field.gd:358 (CacheChime), projectile.gd:235 (_ping), activities.gd:1193 (_find_sound).
- `git grep -n -P 'WHINE_LEAD|COLLAPSE_LAND|JOLT_TELL_LEAD' TIP` (whole tree): 6 hits, the three declarations in foley_audio.gd:7-9 and one use each in events/fleet.gd:307, prop_crew.gd:280 and jolt_layer.gd:189. No test, tool or document names them.
- `git grep -n -P 'foley_audio\.gd' TIP -- sketches/core-loop scripts`: callers are jolt_layer, prop_crew, events/fleet, events/rubble_fall, presentation/special_audio, tests foley_audio_test, positional_cue_levels_test and wav_io_test, and tools/test_batch_driver.gd.
- `git grep -n -P 'loop_stream\(' TIP`: scrap_field:360, special_audio:19, activities:1195, plus 3 tests.
- audio.gd public calls (`grep -P '^(static )?func [a-z]'`): 101. There is no positional or 3D call, only play and play_at (play_at adds distance_db to a 2D play). audio.gd does not preload foley_audio.gd and has no class_name.
- game.gd:265-298: world, combat and build are built before presentation, so ctx.audio() is null during module setup and non-null during a run. activities.gd:888 already calls ctx.audio() at site build time, the same moment _find_sound runs.
- tests/unit/sound_boundaries_case.gd AUDIO_LOOKUP pins every src line that contains has_method("audio"), call("audio"), get("audio") or presentation.audio (4 has_method lines in src today). A new has_method("audio") guard would therefore fail that pin, so the plan uses no guard of that shape.
- tests/sound_twins_test.gd scan_text builds facts like site:<file>:<func>:<cue> from `(?:one_shot|player)\("cue"` and `^const X := "cue"`. sound_twins.gd lists site:fleet.gd:_step_line:zipline_whine, site:fleet.gd:_lift:lift_cage_arrive, site:fleet.gd:_zipline:zipline_snap, site:fleet.gd:cut_line:zipline_snap and site:projectile.gd:top:vault_rise. Two fleet tokens quote the old call text: `FoleyAudio.player("zipline_whine", trolley)` and `FoleyAudio.one_shot("lift_cage_arrive", self, state.mark`.
- Projectile tests with a plain root (danger_read_grammar_test:283, threat_grammar_test:276, telegraph_held_looks_test:34): none of their Ball doubles has planar_velocity, so ball_can_reach() is false and _ping never runs. enemy_body_cues_test passes _game.ctx.root. combat.gd:4043 and camp_sandbox.gd:259 pass ctx.root, which is the game.
- EventKinds.WORLD_ROWS holds kindness_offered (event_kinds.gd:743) and world_row is WORLD_ROWS.get(kind, {}), so the branch at stake_devices.gd:351-352 can never run. audio.gd:2199 plays the kindness chime from the world fact.
- Enemy spec: combat.gd:536 fleet.dress adds "fleet"; counter.gd:64 sets fleet before _build_tool. Precedent for fleet.ctx: boom_tender.gd:366 and drill_crew.gd:161.
- dig_highdraft_events_test's inner Ctx double (player, run, events) has no audio(). That test lands a lift cage and a zipline, which reach the fleet sound lines. park_events_fleet_test's StageWorld has no ctx, and fleet's existing `"ctx" in world` guard covers it.

**Parts.**
- **audio.gd: three thin calls (lands after C32).** Add `const FoleyAudio := preload("res://src/presentation/foley_audio.gd")` beside the other preloads, and after distance_db (about line 1783, away from C32's special_spawned to _special_gone block at about 2972-3020) add: `func foley_one_shot(id: String, parent: Node, at: Vector3) -> bool: return FoleyAudio.one_shot(id, parent, at)`; `func foley_player(id: String, host: Node3D) -> AudioStreamPlayer3D: return FoleyAudio.player(id, host)`; and `func bank_3d(id: String, db := 0.0, loop := false) -> AudioStreamPlayer3D`, which builds AudioStreamPlayer3D.new() with stream = SfxBank.loop_stream(id) if loop else SfxBank.stream(id), bus = "SFX" (the literal the callers use today) and volume_db = SfxBank.trim_db(id) + db. bank_3d sets no unit_size or max_distance, so the ping keeps the engine defaults and the callers set reach themselves. The names keep the sound_twins scan the same: `foley_one_shot("x"` and `foley_player("x"` still match `(?:one_shot|player)\("`, and `bank_3d(` matches nothing. Weighed against: routing through play_at, which turns a 3D sound into a 2D one and changes the output; and a guard on world_root, which the AUDIO_LOOKUP pin forbids.
- **Lead constants move to their gameplay owners.** Delete WHINE_LEAD, COLLAPSE_LAND and JOLT_TELL_LEAD from foley_audio.gd. Add `const WHINE_LEAD := 2.0` to world/events/fleet.gd (read at _step_line:307), `const COLLAPSE_LAND := 0.12` to combat/prop_crew.gd (knock_prop:280, `fall.land_lead = COLLAPSE_LAND`) and `const JOLT_TELL_LEAD := 1.0` to combat/jolt_layer.gd (_live:189). jolt_layer keeps its FoleyAudio preload for its sounds, so its pair stays.
- **world/events/fleet.gd.** Add a private `_audio()` that returns `world.ctx.audio() if "ctx" in world and world.ctx != null else null`, the same guard the file already uses for world.ctx.player and events. Route _lift:153 lift_cage_arrive, _zipline:256 zipline_snap and cut_line:330 zipline_snap through `foley_one_shot`, and _step_line:308 through `state.whine = audio.foley_player("zipline_whine", trolley) if audio != null else null`, keeping the `not state.has("whine")` gate and the .play(). Delete the FoleyAudio preload. In sound_twins.gd, rewrite the two fleet tokens (lines 146 and 148) to the new call text. The fact ids do not change.
- **combat/prop_crew.gd.** In _build_tool:64, `var ctx = fleet.ctx if fleet != null else null`, `var audio = ctx.audio() if ctx != null else null`, then `var presence = audio.foley_player("prop_crew_presence", self) if audio != null else null`, keeping the autoplay line. This follows the boom_tender precedent, so it is safe when a spec has no fleet. Delete the FoleyAudio preload. The RubbleFall preload (combat->world) is a different pair and stays.
- **combat/projectile.gd.** _ping: `var audio = world_root.audio() if world_root != null else null`, return if null, then `var player = audio.bank_3d(RIM_PING, RIM_PING_DB)`, add_child, connect finished to queue_free, play. Keep `const RIM_PING := "vault_rise"` so the fact site:projectile.gd:top:vault_rise holds. Delete the SfxBank preload. world_root is ctx.root, the game, from both spawners. context.gd already calls root.audio() on a Node3D-typed var, so this compiles. The plain-root tests never reach _ping.
- **world/activities.gd.** Change _find_sound(id, reach) to _find_sound(wall, id, reach). It calls `ctx.audio()`; with no audio it adds nothing; otherwise `p = audio.bank_3d(id, 0.0, true)` with the same name FindTell, unit_size reach*0.25, max_distance reach, position (0, 2, 0.6) and autoplay, then wall.add_child(p). Move both callers (_seep_tell:1141 and _radio_tell:1189). Delete the SfxBank preload.
- **world/stake_devices.gd.** Preferred: delete the dead fallback in _offer_made (lines 347-352: the motif and audio locals and the if that calls SfxBank.has_recipe and play_at) and the then-unused `const KINDNESS_CHIME := "mind_wrong_"`, then drop the SfxBank preload. The brief must name this delete under ruling es, because writer rule 4 forbids deleting code that only looks dead. If the Gate will not name it, add `func has_sound(id) -> bool: return SfxBank.has_recipe(id)` to audio.gd as a fourth call and keep the branch.
- **Test double that follows the new call.** tests/dig_highdraft_events_test.gd: add `func audio(): return null` to the inner Ctx class (line 50), so fleet's `world.ctx.audio()` resolves. No check changes. This is the only test edit, and none of the sound tests change.
- **Baseline rewrite.** `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline` removes the 5 L20 entries (projectile->sfx_bank, prop_crew->foley_audio, activities->sfx_bank, stake_devices->sfx_bank, events/fleet->foley_audio) and any L16 cycle entry that goes stale (projectile, prop_crew, activities, events/fleet and stake_devices are all on L16). The shrink-only check must pass.

**Left, with reasons.**
- jolt_layer.gd's sounds (presence, tell/jam/fizzle, break) and its foley_audio pair. positional_cue_levels_test builds a JoltLayer with no game and checks every player. Moving them needs the Gate to let that sound test give its fixture an audio owner, so it goes to a later slice.
- rubble_fall.gd's warn and land one-shots and its foley_audio pair. foley_audio_test configures a RubbleFall with no game and checks Foley_cave_in_rumble, Foley_cave_in_debris and the land_lead timing. The same Gate call is needed.
- scrap_field.gd's CacheChime raw player and its sfx_bank pair (BMB-02). drop_panel lies inside the LOGIC_SHA span of scrap_pickup_asset_test, so any edit there changes a pinned hash, and ScrapField holds no ctx (build.gd:1097 would hand the chime in). This needs the Gate to allow re-recording LOGIC_SHA.
- special_audio.gd's foley_audio preload: presentation to presentation, not upward.
- prop_crew.gd -> world/events/rubble_fall.gd: an upward pair, but not a sound pair.

**Done looks like.** The L20 baseline no longer lists projectile->sfx_bank, prop_crew->foley_audio, activities->sfx_bank, stake_devices->sfx_bank or events/fleet->foley_audio (3 sound pairs left: scrap_field, jolt_layer, rubble_fall). `git grep -n -P 'AudioStreamPlayer3D\.new\(' -- src/{build,combat,world}` prints only scrap_field.gd. WHINE_LEAD, COLLAPSE_LAND and JOLT_TELL_LEAD live in fleet.gd, prop_crew.gd and jolt_layer.gd, and foley_audio.gd declares no timing. audio.gd gains foley_one_shot, foley_player and bank_3d, and nothing else changes in it. Every sound test and scripts/audio-gate.mjs pass with no edit, the sound_twins universe has the same fact ids before and after, and npm run sketch:lint passes with the rewritten baseline.

**Focused tests.**
- tests/positional_cue_levels_test.gd (levels, files and bus of every foley and jolt cue)
- tests/foley_audio_test.gd (foley streams and rubble_fall warn/land timing)
- tests/wav_io_test.gd (foley and jolt stream bytes)
- tests/jolt_layer_test.gd (Foley_jolt_layer_presence in a Game; JOLT_TELL_LEAD timing through the tell)
- tests/sound_twins_test.gd and tests/sound_own_recipes_test.gd (site facts for fleet's zipline_whine, lift_cage_arrive and zipline_snap, prop_crew's warn_sound, projectile's vault_rise; tokens in sound_twins.gd)
- tests/unit/sound_boundaries_case.gd (AUDIO_LOOKUP pin, bus constants)
- tests/enemy_body_cues_test.gd (RIM_PING ping count)
- tests/spillway_finds_test.gd (FindTell autoplay and max_distance per find)
- tests/stake_devices_test.gd (kindness fact and cue log)
- tests/enemy_prop_crew_test.gd, tests/dig_combat_test.gd, tests/prop_crew_clearance_test.gd (prop crew spawn and collapse, COLLAPSE_LAND path)
- tests/park_events_fleet_test.gd and tests/dig_highdraft_events_test.gd (fleet lift and zipline with doubles, WHINE_LEAD path)
- tests/danger_read_grammar_test.gd, tests/threat_grammar_test.gd, tests/telegraph_held_looks_test.gd (plain-root shells never ping)
- tests/special_audio_test.gd and tests/special_cues_test.gd (shared FoleyAudio.player through special_audio)
- node scripts/audio-gate.mjs
- npm run sketch:lint
- one plain `npm run sketch:fast -- --base origin/entropy/gate`

**Risks.**
- File overlap with C32: audio.gd is shared. C32 (LEAD-193, the splitter break-cue rule) edits special_broken and the SpecialCues use in audio.gd. C34's addition is about 20 lines after distance_db plus one preload, and does not overlap C32's lines, but under the round's one-owner rule C34 should wait for C32 to land and branch from that tip. sound_twins.gd may also be touched by C32 if the special facts move; check C32's brief.
- Possible overlap with C33 ('Enemy owns its kind lists and its knock call'): events/fleet.gd:344-353 has a has_method("knock") probe and an enemy.knock call, and prop_crew.gd and jolt_layer.gd are counter.gd subclasses. If C33 claims any of these, either C33 lands first or C34 drops that file. My plan does not touch enemy.gd, counter.gd or combat.gd.
- scripts/sketch-lint.baseline.json is rewritten by any unit that shrinks a baseline (G65 likely, and C33 if enemy loads change). The Gate regenerates it with --write-baseline at each merge.
- Prop crews spawned before presentation exists (for example warm-up instances at boot, if any) would get no presence loop, where today they get one. This is not heard in play, but the writer should confirm no boot-time spawn path keeps a live prop crew.
- Sound output must stay byte-for-byte the same: bank_3d keeps bus "SFX" (not MixRows.resolve_bus) and leaves unit_size/max_distance at engine defaults for the ping. The foley wrappers pass straight to FoleyAudio, so names (Foley_<id>), db and range stay the same.

**Not settled.**
- Whether the Gate names the stake_devices dead-branch delete under ruling es, or wants the has_sound(id) wrapper on audio.gd instead (a fourth call).
- Whether adding `func audio(): return null` to dig_highdraft_events_test's Ctx double counts as a test following the new owner. Without it fleet cannot move, because a has_method("audio") guard in src fails the AUDIO_LOOKUP pin.
- C33's exact file list. I could not see it, so the overlap on events/fleet.gd and prop_crew.gd is a flag, not a finding.
- The later slice for jolt_layer, rubble_fall and scrap_field needs Gate leave to change positional_cue_levels_test and foley_audio_test (give the fixture an audio owner) and to re-record LOGIC_SHA in scrap_pickup_asset_test. Without that leave, those 3 pairs stay on the baseline.
- Fits one session: yes (about 11 files, small edits, Gemini 4 Neon as game-code writer per rule 11). I did not run Godot. Everything above was settled by reading at aeb4f4105.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- stake_devices.gd: `const EventKinds := preload("res://src/core/event_kinds.gd")` (line 7) has one use, line 351, inside the dead branch. `git grep -n -P '\bEventKinds\b' TIP -- src/world/stake_devices.gd` printed 2 lines (the preload and 351). Deleting the branch without the preload leaves a dead load. Delete lines 347-349 too (the `motif` local and its ctx.run.class_def read) and the `audio` local at line 350.
- Projectile.setup callers the scout did not list: tests/parts_test.gd:177 and :188 (both pass `_game.ctx.root`, a Game, so they are safe) and tests/enemy_body_cues_test.gd:111 and :116 (Game). `src/combat/dispatcher.gd:545` only calls the static `Projectile.lob_velocity` and never builds a shell. tools/danger_read_capture.gd reads only `Projectile.BLAST_RADIUS`. None of these breaks.
- Tests whose ctx is a Dictionary: bay_map_limit_test sets `_world.ctx = {...}` on a real World, and burden_sweep, ultimate_knobs, mecha_motion and weapon_ball_craft do the same on other objects. Calling `.audio()` on a Dictionary crashes, where the existing `world.ctx.events` key read does not. I checked each one: none reaches fleet `_lift`/`_zipline`/`_step_line`/`cut_line`, prop_crew `_build_tool`, activities `_seep_tell`/`_radio_tell` or projectile `_ping`. bay_map_limit never puts the world in the tree or calls setup. No break.
- Combat Fleet objects whose ctx has no audio(): challenge_dials_stage, challenge_dials_warden, hazard_land, warden_counter_pulse, warden_meltdown_slag and warden_variants all set `fleet.ctx = CtxDouble.new()` or `WardenCtx.new()`. Only the Warden gets that fleet. Guards come from fleet.spawn_guard, which calls combat.spawn_enemy, which calls combat.fleet.dress, so any prop crew carries the real Context. No break, but this is why a has_method guard is not needed.
- camp_sandbox.gd `_spec_for` (lines 196-199) sets `spec["fleet"] = combat.fleet` for every fleet kind, so sandbox prop crews keep their presence loop. mind.gd:93 also passes `ctx.spawner.fleet`. Both are safe; I list them as callers of the prop_crew route.

**Claims in the scope that are wrong.**
- Small: the scout says the find-tell players are built at the same moment as activities.gd:888. That is true, but they are reached through `_build_entry` (line 616), then `_dress_find` (1100) or `_dress_patch_wire` (1114), then `_radio_tell`/`_seep_tell`. That path runs from the stage_entered/launched signals connected in `setup`, never during `_boot("world")`, so ctx.audio() is non-null in play. The conclusion stands.
- No claim that breaks the plan. I re-ran these and they matched. 8 L20 sound pairs: baseline lines 490, 530, 542, 544, 592, 636, 640, 673. 6 hits for the three lead constants. 3 lower-layer `AudioStreamPlayer3D.new(` builds: scrap_field:358, projectile:235, activities:1193 (the other 3 are in presentation). LOGIC_SHA spans `func lay_out(` (237) to `func _add(at:` (626), and drop_panel (344) is inside it. positional_cue_levels_test calls JoltLayer.setup(null, null, fixture, ...). foley_audio_test builds a RubbleFall on its own. EventKinds.WORLD_ROWS is a `const` (event_kinds.gd:649) that holds kindness_offered, so the stake_devices branch is dead. Presentation always builds `audio` (presentation.gd:85), so every Game has an audio node.

**Overlap with the unit in flight.**
- No unit is in flight. Overlaps with other round-67 candidates:
- C32 shares sketches/core-loop/src/presentation/audio.gd. C34 adds one preload plus three calls after distance_db (line 1767); C32 works around special_spawned/special_tell/special_drop (lines 2953-3020). The lines do not meet, but under the one-owner rule C34 branches from the tip after C32 lands.
- C32 may also need sketches/core-loop/src/presentation/sound_twins.gd: the `special:%s.tell` facts come from SpecialCues.SPECIALS, and C32 moves the special-cue rule. It may also need foley_audio.gd, because special_audio.gd:19 calls FoleyAudio.player. C34 edits sound_twins.gd lines 146 and 148 (the fleet tokens) and deletes foley_audio.gd lines 7-9. Check C32's brief; if it names either file, C34 waits.
- C33 ('Enemy owns ... its knock call') may claim sketches/core-loop/src/world/events/fleet.gd: `_impact` at lines 344-353 has a `has_method("knock")` probe and an `enemy.knock` call. `git grep -n -P 'has_method\("knock"\)|\.knock\(' TIP -- src` printed about 60 sites, fleet.gd among them. prop_crew.gd and jolt_layer.gd are counter.gd subclasses. If C33 takes fleet.gd or prop_crew.gd, C33 lands first or C34 drops that file.
- scripts/sketch-lint.baseline.json is rewritten by every unit that shrinks a baseline (G65 for the comment rule, and C33 if enemy loads change). The Gate regenerates it with --write-baseline at each merge.

**The plan the check recommends.** No plan leaves less code. These alternatives fail: routing through `play_at` changes 3D sound to 2D. Reusing `FoleyAudio.player(id, host, source)` for vault_rise or find_* crashes, because it reads `Cues.ROWS[id]` and those ids are not in it. Merging bank_3d into foley_player mixes two level tables. Two small tightenings. (1) In fleet.gd, a private `_audio()` or a local `var audio` at each of the four sites are equally small. Write each one-shot as `if audio != null: audio.foley_one_shot(...)`, not as a standalone `x if c else y` (GDScript warns on a standalone ternary). (2) The jolt_layer JOLT_TELL_LEAD move is optional: it does not drop the jolt_layer->foley_audio pair. It costs one line, though, and leaves foley_audio.gd with no timing, so keep it. Recommended order: C32, then C34 (and C33 first if it claims events/fleet.gd or prop_crew.gd).

**What the brief must carry.**
- stake_devices.gd delete set (name it under ruling es): lines 347-352 (the motif local and its class_def read, the audio local, and the if with its play_at), `const KINDNESS_CHIME := "mind_wrong_"` (27), `const SfxBank` (10) and `const EventKinds` (7, whose only use is line 351). Keep the KINDNESS_FACT emit at 345 and `_swell()`; sound_twins.gd:9 pins that emit. If the Gate does not name the delete, use the `has_sound(id)` fallback and keep EventKinds.
- No `has_method("audio")`, `get("audio")` or `call("audio")` guard anywhere in src. tests/unit/sound_boundaries_case.gd AUDIO_LOOKUP pins the exact list (9 rows). Use `ctx.audio()` and `world_root.audio()` bare, guarded only by null and the existing `"ctx" in world and world.ctx != null`.
- sound_twins.gd tokens (lines 146, 148): the new call text must sit on a line that does not start with `var ` before the `=` (sound_twins_test.gd:279 skips declarations), must stay at least 12 characters, and must stay in `_step_line` and `_lift`. Each call must still match `(?:one_shot|player)\("<id>"`, so the fact ids do not change. Rewrite only the token strings; no fact or `what` text changes.
- activities `_find_sound(wall, id, reach)`: set the name FindTell, unit_size reach*0.25, max_distance reach, position (0, 2, 0.6) and autoplay = true before `wall.add_child`, as today, so the player autoplays when it enters the tree. spillway_finds_test.gd:199-201 checks FindTell, autoplay and max_distance in a Game.
- bank_3d: keep `bus = "SFX"` as a literal on the player. A `const` bus name outside mix_rows.gd fails sound_boundaries_case's bus_const check, and MixRows.resolve_bus could change the bus. Leave unit_size/max_distance at engine defaults for the projectile ping, and keep `volume_db = SfxBank.trim_db(id) + db` and the stream choice (loop_stream when looping, else stream) exactly as today.
- projectile `_ping`: keep `pings += 1` and `_pinged` in `_step_rim` before `_ping()`, and return silently when `world_root.audio()` is null. enemy_body_cues_test checks `pings == 1` and must not depend on audio. Keep `const RIM_PING := "vault_rise"` at the top (fact site:projectile.gd:top:vault_rise).
- prop_crew `_build_tool`: keep the presence player as the first child added (before the body build) and keep `autoplay = true` on it. Follow the boom_tender.gd:366 shape (`var ctx = fleet.ctx if fleet != null else null`).
- Test edits allowed: only `func audio(): return null` on the inner Ctx class of tests/dig_highdraft_events_test.gd (line 50). park_events_fleet_test's StageWorld has no ctx and needs nothing. Name this edit in the brief as a double following the new owner; no check changes.
- Branch from the tip after C32 lands. In audio.gd add only the FoleyAudio preload and the three calls after distance_db.
- Checks: one plain `npm run sketch:fast -- --base origin/entropy/gate` (G30 will pick tests whose doubles lack audio(); telegraph_held_looks, threat_grammar and danger_read_grammar must pass because their balls have no planar_velocity), plus `npm run sketch:lint` after `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`. Expect exactly 5 L20 entries gone (lines 542, 544, 592, 636, 673) and nothing added; any L16 entry that drops goes in the PR text. Also `node scripts/audio-gate.mjs`, which reads only sfx_bank.gd and needs no edit.
