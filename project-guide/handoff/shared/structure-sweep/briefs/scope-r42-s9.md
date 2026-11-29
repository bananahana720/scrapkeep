# Scope of unit S9, round 42

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** S9 (SOUND-06): one way to look up the audio node. Game.audio() stays the one owner call. Code that holds a ctx reaches it through one new forwarding method, Context.audio(). Slice 1 covers src/ only; tools/ is slice 2; tests are left alone.

**Why.** At da7617bcd there is no autoload, group, node path or static that holds the audio node. The node is the field `Presentation.audio` (presentation.gd:42, built at :85), and `Game.presentation` holds the Presentation. `Game.audio()` (game.gd:541-542, body `presentation.get("audio")`) is the one accessor that already exists. Callers in src/ still reach the node seven ways, 44 hits outside the owner's line, each with its own null guard. The live ways are: (1) `game.audio()` or `root.audio()`, 19 hits in 10 files; (2) the `presentation.audio` field through `ctx.root.get("presentation")`, 12 hits in 6 files; (3) `presentation.get("audio")` or `pres.get("audio")`, 6 hits in 5 files; (4) `get_parent().get("audio")` or `host.get("audio")`, 4 hits in 3 files; (5) `ctx.root.call("audio")`, 1 hit in world_fx.gd; (6) `_chain(ctx, ["root","presentation","audio"])`, 2 hits in destructibles.gd; (7) `ctx.root.get_node_or_null("Presentation")` then `.audio`, 4 lookups in activities.gd. Five more sites wrap the lookup in a `has_method("audio")` guard.

A cached `ctx.audio` field, as the survey proposed, would break behaviour. Tests swap the node in place with `game.presentation.audio = stub` (arena_stands_camp_test:179-194, call_in_test:228/294, audio_cue_resolution_test:84), and a cached field would keep the old node. A static helper on Context has a different problem: none of the 12 caller files loads context.gd today (only game.gd does), and context.gd loads run_state.gd, which loads build/ and world/ scripts. Twelve new loads could form a load loop.

An instance method is safer: `func audio(): return root.audio() if root != null and root.has_method("audio") else null` on Context. It follows the existing helpers `build_module()`, `burst()` and `hit_stop()`, holds no state, keeps the swap seam working, keeps the one guard in one place and adds no layer. In production `ctx.root` is always the Game (game.gd:225), so every caller gets the same object it gets today. The sound models (SoundArbiter: audio.gd, music_arbiter.gd, melody_lease.gd, deck_moves.gd, ace_sequencer.gd) are not touched, and no modelled state changes.

**Files it would change.**
- sketches/core-loop/src/core/context.gd
- sketches/core-loop/src/boss/waking.gd
- sketches/core-loop/src/combat/cannon_kit.gd
- sketches/core-loop/src/combat/ultimate.gd
- sketches/core-loop/src/combat/combat.gd
- sketches/core-loop/src/combat/hero_hooks.gd
- sketches/core-loop/src/combat/kest_kit.gd
- sketches/core-loop/src/presentation/quiet_gun.gd
- sketches/core-loop/src/presentation/highdraft_scenery.gd
- sketches/core-loop/src/presentation/world_fx/world_fx.gd
- sketches/core-loop/src/world/activities.gd
- sketches/core-loop/src/world/destructibles.gd
- sketches/core-loop/src/world/stake_devices.gd
- sketches/core-loop/src/world/world.gd
- sketches/core-loop/src/ui/ability_bar.gd
- sketches/core-loop/src/ui/moss_bubble.gd
- sketches/core-loop/src/ui/workshop.gd
- sketches/core-loop/tests/destructibles_look_test.gd
- sketches/core-loop/tests/audio_cue_resolution_test.gd
- sketches/core-loop/tests/unit/sound_boundaries_case.gd
- any test whose fake ctx is reached by a moved line (candidates: tests/stake_mend_refusal_test.gd, tests/highdraft_scenery_test.gd, tests/park_events_ancient_test.gd, tests/park_place_test.gd)
- sketches/core-loop/ARCHITECTURE.md (line 86, the list of Context helper methods)
- sketches/core-loop/CONTRACTS.md (the context table at lines 58-80 and the Sound line at 731)

**Searches it ran.**
- Repository: /Users/hanabanana/projects/scrapkeep/artifacts/local/wt-entropy/probe. Tip: da7617bcd.
- git grep -n -P '\.audio\b|get\("audio"\)|\.audio\(\)|"audio"' TIP -- src tools: 74 lines (47 in src, 28 in tools; the 3 attack_sheet_core.gd lines are a file path, not a lookup).
- Count per way, src/tools/tests (hits/files). presentation\.audio\b: 12/6, 24/12, 144/94. presentation\.get\("audio"\): 6/5, 0, 2/2. get_parent\(\)\.get\("audio"\)|host\.get\("audio"\): 4/3, 0, 0. \.audio\(\): 19/10, 0, 9/5. call\("audio"\): 1/1, 0, 0. _chain\([^)]*"audio": 2/1, 0, 0. get_node_or_null\("Presentation"\): 4/1, 0, 0.
- Same counts by folder, src only (owner line excluded): boss 1, combat 6 plus ultimate.gd's call through cannon_audio(), world 12, ui 16, presentation 9.
- git grep -n -P 'has_method\("audio"\)' TIP -- sketches/core-loop: 5 hits in highdraft_scenery.gd:106, world_fx.gd:125, hud.gd:1695, camp_hub.gd:954 and stake_devices.gd:372. Separately, `audio|sound.has_method(...)` guards on the node itself: 17 hits in 12 src files.
- git grep -n -P 'get_node(_or_null)?\("[^"]*Audio|group.*audio|static var audio|Audio\.instance' TIP: 0 hits that look up the audio node. project.godot has no [autoload] section.
- Handed-in or held references (pattern ^var (_)?audio\b|setup\([^)]*audio): juice.gd:85, panel_fx.gd:19/29, reward_ceremony.gd:32/55, world_fx.gd:50, world_fx_anchor.gd:27, radio_deck.gd:16. presentation.gd:109/144/147 hands them in.
- Tests that swap or fake the node (\.audio\s*=): 19 lines, among them arena_stands_camp_test, call_in_test, audio_cue_resolution_test, destructibles_look_test:340, park_natural_test:117, title_thump_test, panel_pop_sync_test and world_fx_sound_test.
- func audio\( in tests: 3 game fakes (w45_perf_audit_unit4_test:95, w45_perf_hud_unit3_test:375, w46_a1_audio_test:126). ^\s*var presentation in tests: 4 fakes shaped like a root or game (audio_cue_resolution_test FakeGame, destructibles_look_test FakeRoot, park_natural_test, park_cave_in_test).
- ^class \w*(Ctx|Context)\w* in tests/tools: 67 files. Per changed file, the tests that name it and define a fake ctx: combat.gd: park_events_ancient_test. highdraft_scenery.gd: highdraft_scenery_test (FakeCtx root=null). stake_devices.gd: stake_mend_refusal_test (FakeCtx has no root). world.gd: park_place_test. companion_body.gd: companion_drivers_test. title_stage.gd: title_thump_test.
- ctx.root = in tests: 11 files. Stand-in roots: a plain Node3D (pack_pressure, bake_warm, first_warm, park_place), test World classes (park_* and hazards_hit_everyone), FakeRoot (destructibles_look_test) and game_root (works_surge).
- cannon_audio\( has 4 callers in cannon_kit.gd plus ultimate.gd:1032. _h1_audio\( has 1 caller (hero_hooks.gd:333). The per-file _audio() helpers in quiet_gun, moss_bubble, workshop, pause_menu, screens and stake_devices have no callers outside their files.
- Formal pages that name touched files: context.gd (destructibles-coverage.md, via break_props), destructibles.gd (Destructibles.tla), combat.gd (DeferredEffects, WeaponCadence, YardLock pages), cannon_kit.gd (deferred and weaponcadence coverage), world.gd (destructibles and yardlock coverage). sound-coverage.md names only audio.gd, music_arbiter.gd, melody_lease.gd, deck_moves.gd and ace_sequencer.gd, and none of them change.
- Guards that read lookup spellings: scripts/challenge/gates-lib.mjs:365 AUDIO_READS has /presentation\.audio/, but it scans only the bot driver files, so it is unaffected. The sound_twins_test patterns key on play( and are unaffected. check-docs.mjs checks only Context `var` fields against ARCHITECTURE.md, not methods.

**Parts.**
- **1. The owner call for ctx holders.** src/core/context.gd gains one method: `func audio():` returning `root.audio() if root != null and root.has_method("audio") else null`. Game.audio() in game.gd:541 stays exactly as it is, so the unit does not touch game.gd. Add `audio()` to the helper list on ARCHITECTURE.md line 86 and one row to the context table in CONTRACTS.md.
- **2. Lower layers (boss, combat, world) move to ctx.audio().** waking.gd:937-938: `var audio = ctx.audio() if ctx != null else null`. cannon_kit.gd: delete `cannon_audio()` (420-422); lines 426, 478 and 505 call `ctx.audio()`; ultimate.gd:1032 `combat.cannon.cannon_audio()` becomes `ctx.audio()`. combat.gd:1806-1807 and 2297-2298 become `ctx.audio() if ctx != null else null`. hero_hooks.gd: delete `_h1_audio()` (51-53); line 333 calls `ctx.audio()`. kest_kit.gd:594 and 642 call `ctx.audio()`. activities.gd: the four `ctx.root.get_node_or_null("Presentation")` lookups (888-889, 1581-1585, about 2610-2612, about 2637-2639) become `var audio = ctx.audio()` with `if audio != null`; keep the `has_method("activity_cue")` guard and the `not s.interior.is_empty()` condition at 889. destructibles.gd `_sfx_of` (979-981): replace both `_chain` lines with `var audio: Variant = _ctx.call("audio") if _ctx != null and _ctx.has_method("audio") else null`. That `_ctx` guard matches the file's existing `build_module` read at :951, because ctx here can be a Dictionary of options. Leave `_weight_of`'s juice chain alone. stake_devices.gd `_audio()` (370-372): its body becomes `ctx.audio() if ctx != null else null`, or inline it at :350 and delete the helper. world.gd:450-451: read `ctx.audio()` once into a local and use `sound.park_transport(...) if sound != null else {}`.
- **3. Presentation modules that are not Presentation's children.** quiet_gun.gd `_audio()` body (109-110) becomes `module.ctx.audio() if module != null else null`. highdraft_scenery.gd `_beat_offset` (105-106) becomes `var sound = ctx.audio() if ctx != null else null`; keep the `has_method("beat_offset_s")` guard on the node. world_fx.gd:125 becomes `audio = ctx.audio()`.
- **4. UI files that hold the game move to game.audio().** ability_bar.gd:218-221 becomes `var audio = game.audio() if game != null else null`. moss_bubble.gd:484-485 becomes `return _game.audio() if _game != null else null`. workshop.gd:448-450 becomes `var audio = game.audio() if game != null else null`, keeping its `has_method("play")` filter. CONTRACTS.md:731 then says `game.audio().play(...)` in place of `presentation.audio.play(...)`.
- **5. Test doubles follow the new call (hard limit 1 allows this).** destructibles_look_test FakeRoot gains `func audio(): return presentation.audio` (or drops FakePres for a direct audio field). The check text 'via ctx.root.presentation.audio' is reworded; its condition does not change. audio_cue_resolution_test FakeGame gains `func audio(): return presentation.audio`. Each fake ctx that a moved line reaches gains `func audio(): return null`, or returns its own fake. Likely: stake_mend_refusal_test FakeCtx, highdraft_scenery_test FakeCtx, park_events_ancient_test FakeCtx and park_place_test StandInCtx. Find them by running the tests below. No expected value changes.
- **6. Guard.** In tests/unit/sound_boundaries_case.gd, one `t.eq` over `SourceScan.matching(t, ["res://src"], PATTERN)`. PATTERN is `presentation\.audio\b|get\("audio"\)|call\("audio"\)|"presentation", "audio"`. The allow-list is exactly game.gd (the owner) plus the three children of Presentation left in place: presentation/companion_body.gd, presentation/title_stage.gd and presentation/spillway_story.gd. A new lookup spelling, or a fourth child reading its parent's field, then fails.
- **7. Slice 2 (separate, small): tools.** Replace 24 `_game.presentation.audio` / `presentation.audio` reads in 12 tools with `_game.audio()`: ace_bounce 3, bot_run 4, first_timer 1, interp_audit 1, matchup_lab 2, perf_bench 5, posture_sweep 2, power_read 1, press_latency_capture 1, priority_proof 2, sysaudit/first_15_probe 1, traversal_line 1. Widen the guard's roots to res://tools. It is kept out of slice 1 because bot_run.gd, traversal_line.gd and posture_sweep.gd are named by 32, 12 and 11 tests, which roughly doubles the fast check's pick. All 12 tools run on a real Game, so the edit is mechanical.

**Left, with reasons.**
- game.gd: the owner. `Game.audio()` and its 4 internal uses (game.gd:513, 722-723, 780, 936) stay; nothing in game.gd changes, which keeps H3's file untouched.
- presentation.gd's `var audio` and the references it hands in (juice.audio, panel_fx.setup, reward_ceremony.setup), plus world_fx_anchor._audio and radio_deck's cached `_audio`. This is injection inside the owner's own tree, and tests use it as a seam (panel_pop_sync_test `fx.audio = stub`, world_fx_sound_test `fx.audio = fake`, pack_pressure_test `shown.audio`).
- companion_body.gd:197, title_stage.gd:229/329 and spillway_story.gd:184 (`get_parent().get("audio")` / `host.get("audio")`). They read their own parent's field, and their tests are built around a parent stand-in (title_thump_test sets `host.audio` to null, RefCounted or Audio; companion_drivers_test uses `pres.audio`, `body.get_parent().audio`). Moving them would rewrite two fixtures and leave no less code. The guard pins them as the only three.
- Callers already on `game.audio()` (radio_deck, ending_sequence, hud, jukebox_page, pause_menu, screens, settings_pages, camp_hub), including the `has_method("audio")` guards at hud.gd:1695 and camp_hub.gd:954. Game fakes may lack audio(), and removing a guard does not unify the lookup. settings_pages.gd stays untouched, so it does not collide with H3.
- The 17 `audio.has_method("play"|"chirp"|...)` guards on the node. They protect test doubles that lack the method (for example title_thump_test's RefCounted audio). They are not lookups.
- Tests: 144 `presentation.audio` reads in 94 files and the field swaps (`game.presentation.audio = stub`). These are test seams that read or replace the storage on a real Game. Moving them only adds churn and makes the fast check pick about 94 more tests.
- The 'one route for playing sounds' and music-change parts of SOUND-06, and SOUND-03/COMBAT-14 (lower layers loading presentation). Neither is a lookup.

**Done looks like.** Under src/, nothing outside game.gd and the three allow-listed Presentation children spells `presentation.audio`, `get("audio")`, `call("audio")`, a `_chain` to audio, or a `get_node_or_null("Presentation")` audio lookup. Code holding a ctx calls `ctx.audio()` and code holding the game calls `game.audio()`. `cannon_audio()` and `_h1_audio()` are deleted, and ultimate.gd's caller is moved. The new check in sound_boundaries_case.gd passes on the branch and fails if one old spelling is put back. No test's expected value changes, and doubles change only to offer `audio()`. ARCHITECTURE.md line 86 and CONTRACTS.md name `ctx.audio()` and `game.audio()`. The pull request text says, for the formal sync row LEAD-37, that context.gd, destructibles.gd, combat.gd, cannon_kit.gd and world.gd changed only their audio lookup, with no modelled state touched. It also says activities.gd 1583-1585 and world.gd 450 now stay silent where a presentation with no audio node used to raise a script error; no production path does that.

**Focused tests.**
- One plain `npm run sketch:fast -- --base origin/entropy/gate` (it picks the tests that name combat.gd (29), activities.gd (33), destructibles.gd (21), waking.gd (14) and the rest, plus every SourceScan test, including tests/unit/sound_boundaries_case.gd and tests/sound_twins_test.gd)
- tests/destructibles_look_test.gd
- tests/audio_cue_resolution_test.gd
- tests/cannon_kit_test.gd
- tests/w45_cannon_relics_test.gd
- tests/kest_kit_test.gd
- tests/shot_bits_live_test.gd
- tests/mind_quiet_gun_test.gd
- tests/highdraft_scenery_test.gd
- tests/world_fx_sound_test.gd
- tests/stake_devices_test.gd
- tests/stake_mend_refusal_test.gd
- tests/park_events_ancient_test.gd
- tests/park_place_test.gd
- tests/ui_caller_bubble_test.gd
- tests/ui_ability_slots_test.gd
- tests/arena_stands_camp_test.gd and tests/call_in_test.gd (prove the in-place swap still works)
- Extra separate `--test` call over the 67 test files that define a fake ctx class (the list from the class search above): a fake reached by a moved line fails only when its test runs, and the plain call may not pick it (the LEAD-219 gap)
- npm run sketch:lint; npm run check:docs and npm run check:project (two Markdown files change)

**Risks.**
- The main risk: tests that pass a hand-written fake ctx, and are not picked by the fast check, may now call a missing `audio()` on that fake. 67 test files define fake ctx classes, and today most moved lines tolerate them through `ctx.root.get("presentation")` or `ctx.get("root")`. The extra `--test` call over those 67 files, or the Gate's full gate check, catches it. G30 (LEAD-219), if it lands first, would make the fast check pick them.
- A small behaviour change in error cases only: activities.gd 1583-1585 and 2612/2639, and world.gd 450, crash today on a presentation with a null audio node. After the change they stay silent. In production the node always exists, so a player sees and hears nothing different.
- destructibles.gd `_sfx_of` loses its first `_chain(ctx, ["presentation","audio"])` try. No caller passes a ctx or Dictionary with a `presentation` key (git grep '"presentation"\s*:' finds only pack_pressure_test:509, a dictionary that is not passed to destructibles), so nothing is lost. The writer should confirm with the destructibles tests.
- Formal sync: five files on model coverage pages change (context.gd, destructibles.gd, combat.gd, cannon_kit.gd, world.gd). The change is lookup only, but it adds to the LEAD-37 sync list, and the Mac Studio cannot run the checker.
- Overlap with C13 at the file level: cannon_kit.gd and waking.gd, plus tools/power_read.gd in slice 2. C13 edits their load lines at the top of each file; S9 edits body lines 420-505 and 937-938. Git merges the hunks without help. Land C13 first: it moves about 60 files mechanically and is cheaper on an unchanged tree, and S9 then rebases trivially.
- Overlap with H3: none in code, because S9 leaves game.gd and settings_pages.gd alone. H3 may edit ARCHITECTURE.md or CONTRACTS.md in other sections; if both do, land in either order and expect a trivial doc merge.
- No overlap with T12 (S9 adds no static state and does not touch test_batch_driver.gd or any reset). No overlap with G30 (scripts/ only), but G30 landing first would lower S9's fake-ctx risk.

**Not settled.**
- Which of the 67 fake-ctx tests actually reach a moved line. Reading cannot settle it; for example highdraft_scenery_test's FakeCtx (root=null) reaches `_beat_offset` only if a WindEffects in that test calls `beat_offset`. Running the tests settles it; Godot was not run for this scope.
- Whether Godot 4.7.2's `Object.get("audio")` returns a Callable once Context has an `audio()` method. No src code calls `ctx.get("audio")` or `_ctx_get(ctx, "audio")` today (0 hits), so it does not matter now, but a future `_ctx_get(ctx, "audio")` in destructibles.gd would get a Callable rather than null.
- How long the plain fast-check call takes. Slice 1 alone picks roughly 150 or more tests by name; tools are split off to keep it near the usual 10 to 20 minutes.
- Whether the lint's script-dependency-loop rule would have refused a static `Context.audio_of(ctx)` with new loads of context.gd. It was not checked, because the instance method avoids the question.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- tests/world_fx_test.gd:236-240 passes a Dictionary ctx to WorldFx.hook ({"root": FakeGame, "events": ...}) and then emits stage_entered. That calls world_fx.gd `_on_stage_entered(stage, retry, ctx)` with the Dictionary. The scope's line 125, `audio = ctx.audio()`, raises 'Nonexistent function audio in base Dictionary' before `enter_world` runs, so the midges and air checks that follow fail. Today's line is Dictionary-safe because it goes through `ctx.get("root")` and `has_method`. The scope does not list this test in files_owned or focused_tests.
- tests/world_fx_dressing_test.gd:90 also hooks with a Dictionary ctx ({"root": holder, "events": events}). It emits no stage_entered today, so it does not break, but it belongs in the focused list.
- tests/highdraft_scenery_test.gd:253-258: FakeCtx (extends RefCounted, root=null) goes through Scenery.hook, and on stage entry `_beat_offset.bind(ctx)` becomes WindEffects.beat_offset. highdraft_fx.gd:419 `_step_strikes` calls it every frame while rods exist. Under the scope's `ctx.audio()` this FakeCtx has no audio(). Today highdraft_scenery.gd:105-106 already calls the owner, `ctx.root.audio()`, with a has_method guard.
- tests/stake_mend_refusal_test.gd FakeCtx has no root and no audio(). stake_devices.gd:370-372 `_audio()` already calls the owner, `root.audio()`, read through `ctx.get("root")`. Moving it to `ctx.audio()` adds a crash path and unifies nothing.
- tests/bay_map_limit_test.gd:47 sets `World.ctx` to a Dictionary. world.gd:450 is not reached, because the World is never added to the tree and `_physics_process` would return at `ctx.flow.in_stage()`. It should still be in the focused list as a Dictionary-ctx guard.

**Claims in the scope that are wrong.**
- Part 6's guard pattern contradicts part 2. destructibles.gd `_sfx_of` is planned as `_ctx.call("audio")`, and that matches the guard's `call\("audio"\)` alternative. destructibles.gd is not on the allow-list (game.gd plus three Presentation children), so the new check in sound_boundaries_case.gd fails on the branch. Either drop `call\("audio"\)` from the pattern (world_fx.gd, its only other user, moves anyway) or allow-list destructibles.gd. `_ctx` is typed `Object` (destructibles.gd:97), which is why the file already uses `_ctx.call("build_module")` at :950.
- Part 3 says world_fx.gd:125 'becomes `audio = ctx.audio()`'. That is unsafe: WorldFx.hook takes Dictionary contexts in two tests, so the line must stay Dictionary-safe.
- Part 2 and part 3 move stake_devices.gd `_audio()` and highdraft_scenery.gd `_beat_offset` as if they were separate lookup ways. Both already call the owner (`root.audio()` behind has_method). They are way (1), the canonical call, so moving them unifies nothing and only adds FakeCtx risk.
- The risks section says 67 fake-ctx tests may break and proposes an extra --test call over all 67. Reading settles most of this. Only 5 fake-ctx test files name a touched file directly: audio_cue_resolution, highdraft_scenery, park_events_ancient, park_place and stake_mend_refusal. park_place_test's StandInFlow.in_stage() returns false, so world.gd:450 is never reached. park_events_ancient_test uses only the Combat.Fleet static class and never runs combat.gd's `_pike_cue` or bit hit. The real breaks come from Dictionary contexts (world_fx_test), which the class search does not find.
- Small count slip: `presentation\.audio\b` in tests is 142 hits in 94 files at da7617bcd, not 144. The tools count (24 in 12 files) and the src counts per way (12/6, 6/5, 19/10, 1/1) re-run as stated.

**Overlap with the unit in flight.**
- C13 (LEAD-228): file overlap on src/boss/waking.gd and src/combat/cannon_kit.gd. C13 changes the load lines at the top of each file and S9 changes body lines 420-505 and 937-938. tests/cannon_kit_test.gd is a C13 edit and an S9 focused test. Slice 2 also overlaps C13 on tools/power_read.gd. In docs, C13 likely edits ARCHITECTURE.md:18 and CONTRACTS.md:473/498 (hazard.gd's path and its seam line), while S9 edits ARCHITECTURE.md:86 and CONTRACTS.md:58-80/731. The hunks are separate. Land C13 first: it touches about 61 loading files mechanically, and S9 then rebases with no conflict.
- H3 (CORE-19): no code overlap, because S9 leaves game.gd and settings_pages.gd alone. A doc merge in ARCHITECTURE.md or CONTRACTS.md is possible and trivial, and either order works.
- T12 (TT-03): no overlap found. S9 adds no static state and does not touch test_batch_driver.gd.
- G30 (LEAD-219): no file overlap (scripts/ only). If G30 lands first, the fast check would pick more of the fake-ctx tests, but the Dictionary-ctx break in world_fx_test is caught either way, because that test names world_fx.gd.

**The plan the check recommends.** Keep Context.audio() as specified, `func audio(): return root.audio() if root != null and root.has_method("audio") else null`, and leave game.gd untouched. Move only the sites that spell a lookup other than the owner call.
(a) ctx holders to `ctx.audio()`: waking.gd:937-938; cannon_kit.gd (delete cannon_audio() at 420-422, call ctx.audio() at 426/478/505); ultimate.gd:1032 (its ctx is non-null there, since the same function reads ctx.player); combat.gd:1806-1807 and 2297-2298 (keep `if ctx != null`); hero_hooks.gd (delete _h1_audio() at 51-53, line 333 calls ctx.audio()); kest_kit.gd:594 and 642; the four activities.gd lookups (888-889 keeps the interior condition; 1581-1585, 2610-2612 and 2637-2639 keep the activity_cue guard); world.gd:450 (read ctx.audio() into a local just above the `_publish(events.advance(...))` call, which keeps the call order); quiet_gun.gd `_audio()` becomes `module.ctx.audio() if module != null else null`.
(b) world_fx.gd:125 changes only its spelling and stays Dictionary-safe: `audio = ctx.root.audio() if ctx.get("root") != null and ctx.root.has_method("audio") else null`.
(c) destructibles.gd `_sfx_of`: replace both `_chain(..."audio")` lines with `var audio: Variant = _ctx.call("audio") if _ctx != null and _ctx.has_method("audio") else null`. Production passes {"ctx": Context, "root": ctx.root} from world.gd:356, so the result is the same node.
(d) UI: ability_bar.gd:220-221, moss_bubble.gd:484-485 and workshop.gd:448-449 become `game.audio()` / `_game.audio()` behind their existing null checks.
(e) Leave highdraft_scenery.gd and stake_devices.gd unchanged: both already call the owner with duck-typed guards that their FakeCtx tests rely on.
(f) Doubles: destructibles_look_test FakeRoot gains `func audio(): return presentation.audio`, and audio_cue_resolution_test FakeGame gains the same. No other fake needs changing.
(g) Guard in sound_boundaries_case.gd over res://src with the pattern `presentation\.audio\b|get\("audio"\)|"presentation", "audio"|get_node_or_null\("Presentation"\)` (drop `call\("audio"\)`). The allow-list is game.gd, companion_body.gd, title_stage.gd and spillway_story.gd. Confirm it fails when one old line is put back.
(h) Docs: add `audio()` to ARCHITECTURE.md:86 and one row to the CONTRACTS.md context table, and change CONTRACTS.md:731 to `game.audio().play(...)`.
Slice 2 (tools, 24 reads in 12 files) stays separate as scoped. gates-lib.mjs AUDIO_READS scans only tools/bot_driver.gd and tools/bot_kite.gd, and `\baudio\b` would match either spelling, so slice 2 does not affect it.

**What the brief must carry.**
- world_fx.gd:125 must stay Dictionary-safe. tests/world_fx_test.gd:236 and tests/world_fx_dressing_test.gd:90 hook WorldFx with a Dictionary ctx. Use `ctx.root.audio()` behind the existing `ctx.get("root") != null and ctx.root.has_method("audio")` guard, never `ctx.audio()`.
- Do not touch highdraft_scenery.gd or stake_devices.gd: both already call the owner (`root.audio()`). Remove them from files_owned. highdraft_scenery_test's FakeCtx and stake_mend_refusal_test's FakeCtx have no audio() method.
- The guard pattern must not include `call\("audio"\)`, or destructibles.gd's new `_ctx.call("audio")` line fails it. Keep `_ctx.call(...)`, because `_ctx` is typed Object (destructibles.gd:97), as the file's `build_module` read at :950 already does.
- Only two doubles change: destructibles_look_test FakeRoot (otherwise the check 'F: the game's audio plays via ctx.root.presentation.audio' at :346 goes silent and fails) and audio_cue_resolution_test FakeGame (otherwise ability_bar and workshop call a missing audio()). Each gains `func audio(): return presentation.audio`. The check label at destructibles_look_test:346 may be reworded, but its condition must not change.
- Replace the extra --test call over 67 fake-ctx files with one separate --test call over: world_fx_test, world_fx_dressing_test, highdraft_scenery_test, stake_mend_refusal_test, park_place_test, bay_map_limit_test, park_events_ancient_test, destructibles_look_test, audio_cue_resolution_test, arena_stands_camp_test and call_in_test. The last two prove the in-place `game.presentation.audio = stub` swap still reaches every caller.
- world.gd:450: hoist `var sound = ctx.audio()` inside the `if not calm_bay:` block, above `_publish(...)`. park_transport is evaluated as an argument before `events.advance` today, so the order holds. Keep `contraptions[ctx.flow.stage()].step(` and `\t_show_ride()\n\tif bay.in_yard` unchanged, because tests/cableway_hanger_test.gd:160-163 reads them from world.gd's source text.
- Land after C13: waking.gd, cannon_kit.gd and (in slice 2) tools/power_read.gd overlap, and so do ARCHITECTURE.md and CONTRACTS.md in different sections.
- The pull request text records, for LEAD-37, that destructibles.gd, combat.gd, cannon_kit.gd, world.gd and context.gd changed only their audio lookup and that no modelled state changed. It also records the error-case change: activities.gd 1583-1585, 2612 and 2639, and world.gd 450, now stay silent where a presentation with no audio node used to raise a script error.
- Not settled by reading (Godot was not run): whether an `Object.get("audio")` on a Context returns a Callable once Context has an audio() method. There are 0 such reads in src/tests/tools today (`_ctx_get(ctx, "audio")`, `ctx.get("audio")`, `"audio" in ctx`), so the writer should only confirm the count stays 0.
