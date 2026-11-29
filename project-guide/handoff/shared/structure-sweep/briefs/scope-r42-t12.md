# Scope of unit T12, round 42

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T12 (TT-03): one owner and one convention for resetting static state between warm-batched tests. First slice: the batch driver stops writing other files' statics, calls one reset per owner, wires the reset methods it never calls, and drops 17 entries from the L14 list.

**Why.** At da7617bcd, `_reset()` in sketches/core-loop/tools/test_batch_driver.gd (322 lines, 91 preloads) mixes nine forms of reset:
- 68 `reset_for_tests()` calls, plus one loaded dynamically for w50_asset_hooks
- 3 `_reset()`, and one each of `reset()` (ChallengeDials), `clear_force()`, `reset_ally(tree)`, `reset_prewarm()`, `reset_drain()` and `quiet(false)`
- 16 direct writes into the statics of 15 other files (plus 4 `Engine.*` lines the driver rightly owns): Comfort.reduced_motion, FlashGuard.on, SimClock.ticks and threaded_in_bot_runs, Glyphs.device, SettingsPages.last_page, StageLocks.active, EnemyMotion.headless_idle, EnemyClips.headless, WorldFx.current, Footings.plant_ignore_lines, RescueSite.model_path and scarf_path, MusicRows.stem_dir, HighdraftFx.shader_dir, QuietGun.housing_path. WorldFxWord.quiet(false) is the 15th file; that call repeats what PickQuiet.reset_for_tests() already does.

The survey's figure of 21 inline mutations is stale: 16 are left.

Four reset methods are live, but only tests call them; the driver never does:
- HarpoonPhysicsRig.reset_for_tests (8 statics, all on the L14 list)
- DeckFx.clear_cache, CraftedBallGear.clear_cache and WeaponRigFx.clear_cache (one L14 entry each)

Two more oddities:
- World23ChunkCraft._reset() only forwards to its own reset_for_tests(), so one reset has two names.
- GrappleRig._reset() is `pass`.

Moving the 16 writes into their owners makes the rule "the driver calls one reset per owner and writes no other file's static". The lint already follows driver calls into same-file functions, so L14 keeps checking every value. Wiring the four unused resets and giving EnemyMotion and WorldFxWord real resets drops 17 entries (178 to 161).

Two other ways were weighed. A list the driver loops over, or owners registering themselves, would each add a layer and hide the explicit `Alias.method(` lines L14's parser reads (parseBatchDriverResets in scripts/sketch-lint.mjs), so both are rejected.

Honest cost: the slice adds about 45 lines of small owner functions to remove 17 driver lines. The value is ownership, one form, and lint findings that point at the owner. Emptying the whole L14 list (178 entries across about 75 files, mostly lazy mesh, shader and material caches plus lint false positives) is too big for one session and is left for later slices.

**Files it would change.**
- sketches/core-loop/tools/test_batch_driver.gd
- sketches/core-loop/tests/test_batch_reset_test.gd
- sketches/core-loop/src/core/comfort.gd
- sketches/core-loop/src/core/flash_guard.gd
- sketches/core-loop/src/core/sim_clock.gd
- sketches/core-loop/src/core/glyphs.gd
- sketches/core-loop/src/ui/settings_pages.gd
- sketches/core-loop/src/world/stage_locks.gd
- sketches/core-loop/src/presentation/enemy_motion.gd
- sketches/core-loop/src/presentation/enemy_clips.gd
- sketches/core-loop/src/presentation/world_fx/world_fx.gd
- sketches/core-loop/src/presentation/world_fx/world_fx_word.gd
- sketches/core-loop/src/world/park/footings.gd
- sketches/core-loop/src/world/rescue_site.gd
- sketches/core-loop/src/presentation/music_rows.gd
- sketches/core-loop/src/presentation/highdraft_fx.gd
- sketches/core-loop/src/presentation/quiet_gun.gd
- sketches/core-loop/src/presentation/world23_chunk_craft.gd
- sketches/core-loop/tests/slice3_highdraft_mind_perf_test.gd
- scripts/sketch-lint.baseline.json
- scripts/sketch-lint.test.mjs
- scripts/sketch-lint.mjs (only if the optional guard is taken)
- AGENTS.md (only if the optional one-sentence convention edit is taken)

**Searches it ran.**
- git grep -n -P '^\s*static var ' da7617bcd -- sketches/core-loop -> 435 lines in 160 files (src 398, tools 16, tests 21); 11 are indented statics in inner classes (rivet_kit 2, threat_grammar Painter 7, 2 test files)
- _reset() body (driver lines 170-280) counted with grep -o -P '^\t[A-Z]\w*\.\w+(?=\()' -> reset_for_tests 68, _reset 3, reset 1, clear_force 1, reset_ally 1, reset_prewarm 1, reset_drain 1, quiet 1; grep -P '^\t[A-Z]\w*\.\w+ = ' -> 20 writes (4 Engine.*, 16 into 14 preloaded owners); every one of the 91 driver preloads is used in _reset
- git grep -n -P '^static func (reset_for_tests|_reset|reset|reset_\w+|clear_\w+|clear)\(' -- src tools tests -> 93 hits; the set difference against the driver's calls leaves uncalled HarpoonPhysicsRig.reset_for_tests, DeckFx/CraftedBallGear/WeaponRigFx.clear_cache, GrappleRig._reset (pass) and World23ChunkCraft.reset_for_tests (reached only through its _reset wrapper)
- callers outside the driver: HarpoonPhysicsRig.reset_for_tests 2 (harpoon_prop_physics_test), clear_cache 7 (deck_moves_test 3, slice1_patch_and_w1_craft_test 2, weapon_ball_craft_test 2), GrappleRig._reset 1 (grapple_muts_test:362), ChallengeDials.reset( 81 hits in 29 test files, clear_force 9 in 2 tests, reset_ally 3 (src/combat/ally_husk.gd:851 plus tally_ghost_shift_test x2), reset_prewarm 2, reset_drain 1, ExperimentalAudioBank._reset 6, ParkRecipes._reset 1, ChunkCraft._reset 1 (slice3_highdraft_mind_perf_test:345)
- node scan of reset bodies for calls into other owners -> Parts->PartOffers.reset_for_tests, CraftShowcaseAssembly->Lookdev.reset_for_tests (the driver also calls both directly), PickQuiet->WordFxWord.quiet(false), Audio->SfxBank.bake_cancel and VoiceSynth.reset_voice_sidecar; Painter in threat_grammar is an inner class of the same file
- baseline: scripts/sketch-lint.baseline.json L14 has 178 keys and L21 has 1 (tests/support/teardown_noise.gd:_line); the baseline keeps harpoon_physics_rig x8, deck_fx x4, crafted_ball_gear x1, weapon_rig_fx x1, enemy_motion x4 and world_fx_word x2 because nothing the driver calls resets them; a key that no longer offends fails lint ('no longer offends: remove from baseline')
- test_batch_reset_test.gd (558 lines): grep -c per moved field -> already checked: Comfort, FlashGuard, SimClock x2, Glyphs, SettingsPages, StageLocks, EnemyMotion.headless_idle, EnemyClips, WorldFxWord, Footings, RescueSite, MusicRows; not checked: WorldFx.current, HighdraftFx.shader_dir, QuietGun.housing_path and all four uncalled resets
- scripts/sketch-lint.test.mjs:1093 and :1095 pin the live driver's inline values (sim_clock ticks == ['false'], rescue_site model_path == ['MODEL']); the synthetic tests at :1159, :1212 and :1315 cover the parser's inline-value path separately
- overlap: game.gd:1107 set_motion_statics sits in H3's display half (set_quality at 1101 through launches_fullscreen at 1175) and is called from test_batch_reset_test.gd:105; quiet_gun.gd:110, world_fx.gd:125 and settings_pages.gd:232 hold audio lookups S9 may change; no touched file loads boss/hazard.gd or boss/boss_attacks.gd (C13)
- fast-check reach: git grep -l over tests/*_test.gd for the changed paths -> 237 of 1509 tests name one of them

**Parts.**
- **1. Pin first.** In tests/test_batch_reset_test.gd, before any move, add dirty, driver._reset() and check steps for the three moved fields with no check yet: WorldFx.current (set it to a node, expect null), HighdraftFx.shader_dir (expect HighdraftFx.SHADER_DIR) and QuietGun.housing_path (expect QuietGun.HOUSING). Add the preloads they need. Run on the unchanged code and see them pass. Commit.
- **2. The driver's 16 writes move into their owners.** Add `static func reset_for_tests() -> void:` with exactly the value the driver wrote to each owner: comfort.gd (reduced_motion = false), flash_guard.gd (on = false), sim_clock.gd (ticks = false and threaded_in_bot_runs = false), glyphs.gd (device = "kbm"), settings_pages.gd (last_page = 0), stage_locks.gd (active = true), enemy_motion.gd (headless_idle = false), enemy_clips.gd (headless = false), world_fx/world_fx.gd (current = null), world_fx/world_fx_word.gd (_hushed = false and _live.clear(), replacing the driver's quiet(false); every word is freed with tree.root's children first, so nothing visible changes), park/footings.gd (plant_ignore_lines = false), rescue_site.gd (model_path = MODEL and scarf_path = SCARF), music_rows.gd (stem_dir = ""), highdraft_fx.gd (shader_dir = SHADER_DIR) and quiet_gun.gd (housing_path = HOUSING). In _reset(), replace each block of writes with that owner's `Owner.reset_for_tests()` at the same position so the order is unchanged, and delete the 16 writes and the WorldFxWord.quiet(false) line. The tree.root, tween, paused, root size and Engine.* resets stay in the driver, which owns process state. In scripts/sketch-lint.test.mjs, lines 1093 and 1095 read the live driver's inline values; change them to assert `calls.has("reset_for_tests")` for src/core/sim_clock.gd and src/world/rescue_site.gd. The parser's inline-value path keeps its synthetic tests at 1159, 1212 and 1315. Commit.
- **3. Wire the four reset methods the driver never calls, and drop one wrapper.** Add driver preloads and calls for HarpoonPhysicsRig.reset_for_tests() (src/presentation/harpoon_physics_rig.gd) and for DeckFx.clear_cache(), CraftedBallGear.clear_cache() and WeaponRigFx.clear_cache(), keeping their existing names because 7 test call sites use them. Give EnemyMotion.reset_for_tests() `_live_tags.clear()`, `_tag_mesh = null`, `_tag_material = null` and `_enemy_script = null`; all four are rebuilt lazily (enemy_motion.gd:127-247). Delete World23ChunkCraft._reset() (world23_chunk_craft.gd:134), which only forwards. The driver then calls World23ChunkCraft.reset_for_tests(), and tests/slice3_highdraft_mind_perf_test.gd:345 calls ChunkCraft.reset_for_tests(). Line 36 of that test already does, and the label at 346 names the call. Extend test_batch_reset_test.gd with dirty, reset and check steps for each new reset: the 8 harpoon fields are null, DeckFx.cache_size() == 0, both _mesh_cache dictionaries are empty, EnemyMotion._live_tags is empty, and WorldFxWord._live is empty with _hushed false. Commit.
- **4. Shrink the L14 list.** Remove from scripts/sketch-lint.baseline.json L14 exactly the keys lint reports as 'no longer offends': harpoon_physics_rig.gd x8, crafted_ball_gear.gd:_mesh_cache, weapon_rig_fx.gd:_mesh_cache, deck_fx.gd:_cache, world_fx_word.gd:_hushed and _live, and enemy_motion.gd x4. That takes the list from 178 to 161. Edit by hand rather than with --write-baseline, so no other rule's list is rewritten. Commit with step 3 or alone.
- **5. Guard (optional, small).** In scripts/sketch-lint.mjs lintSketch, after parseBatchDriver(driverText), add a finding for each driver.resets entry whose `values` map is not empty: "_reset() writes <rel>'s static <name>; reset it in that script's reset_for_tests()". It reads only the live driver, so the synthetic lintL14 tests are not affected. Add one Node test, and replace the two value pins from part 2 with 'no live driver entry has values'. Leave the parser and strictResets' value path alone; removing them would change the L21 five-forms tests.
- **6. Write the convention down (optional; the Gate decides).** AGENTS.md line 75 says new static state 'must reset in `_reset()`'. Make it: it resets in its owner's reset call, which `_reset()` makes; `_reset()` writes no other file's static. Run npm run check:docs and check:project if this is taken.

**Left, with reasons.**
- Renaming ChallengeDials.reset (81 call sites in 29 tests, and AGENTS.md names it), ShiftVariants.clear_force (used mid-test to un-force a variant), AttackBudget.reset_ally(tree) (has a src caller, ally_husk.gd:851), EventDirector.reset_prewarm, RosterDig.reset_drain, ExperimentalAudioBank._reset and ParkRecipes._reset: each is already one call per owner, so a rename changes only names, adds about 10 test edits and widens the fast check to every park_recipes test. The two private-named _reset() calls from outside are a rule-7 note for a later slice.
- Nested resets: Parts->PartOffers and CraftShowcaseAssembly->CraftLookdev, which the driver also calls directly (idempotent), PickQuiet->WorldFxWord.quiet(false) and Audio->SfxBank.bake_cancel/VoiceSynth.reset_voice_sidecar (a bake-cancel handshake that depends on order). Removing either side changes what test callers such as risk_reward_distribution_test:195 and craft_pipeline_integration_test:153 get.
- The other 161 L14 entries: lazy mesh, shader and material caches across about 60 files (palette_materials, dispatcher, beacon, bake_warm and others), constant-like statics (HighdraftFx.MOTE_COUNTS/STREAK_COUNTS, DeckFx's three filter arrays) and lint false positives (density.gd _live is reset through _live.reset(); park_recipes is guarded by locks). Clearing caches can move the fast check's timing rows; do it per folder in later slices.
- GrappleRig._reset() is `pass` with one test caller (grapple_muts_test.gd:362): a delete candidate, not deleted.
- A list the driver builds or loops over, or owners registering themselves: rejected because each adds a layer and blinds L14's parser, which reads explicit `Alias.method(` lines in _reset().
- The 4 Engine.* lines and the tree.root, tween, paused and window resets stay in the driver.

**Done looks like.** _reset() has no `Alias.field =` line for any src, tools or tests/support script and no WorldFxWord.quiet call. Each of the 15 former inline owners has one reset_for_tests() that the driver calls at the same position. The driver also calls HarpoonPhysicsRig.reset_for_tests and the three clear_cache methods. World23ChunkCraft._reset is gone, with both callers moved. The L14 list is 161 keys (down from 178) and lint reports nothing stale. test_batch_reset_test.gd checks every moved field and every newly wired reset after driver._reset(). Nothing a player sees or hears changes, because every new function runs only from the driver or a test. No package.json edit, no comments added, no file moved.

**Focused tests.**
- tests/test_batch_reset_test.gd (the leak proof: dirty, driver._reset(), check)
- tests/buff_ledger_test.gd (calls driver._reset())
- tests/dev_boundaries_owners_test.gd (scans the driver source)
- tests/slice3_highdraft_mind_perf_test.gd
- tests/harpoon_prop_physics_test.gd
- tests/deck_moves_test.gd
- tests/slice1_patch_and_w1_craft_test.gd
- tests/weapon_ball_craft_test.gd
- node --test scripts/sketch-lint.test.mjs (L14 live-driver and baseline tests)
- npm run sketch:lint
- npm run sketch:fast -- --base origin/entropy/gate --shuffle as the one call. If the Gate wants the plain call kept separate: the plain call, then `--test test_batch_reset_test --shuffle`.
- npm test, node scripts/ci/format-changed.mjs --base origin/entropy/gate, npm run lint:js (scripts/ changed)

**Risks.**
- Fast-check size: 237 of 1509 tests name a changed path (comfort, flash_guard, glyphs, stage_locks and settings_pages are widely loaded), plus every source_scan test for a changed src or tools script. Expect 20 minutes or more, so use the nohup and caffeinate wait from writer rule 8.
- New driver preloads (harpoon_physics_rig, deck_fx, crafted_ball_gear, weapon_rig_fx; weapon_rig_fx pulls in ball_looks, parts, shot_bits and palette_materials) are loaded at batch start. A preload cycle or load-time error would break every batch, so the writer boots one batch early.
- Clearing the EnemyMotion and HarpoonPhysicsRig caches between files makes the next test rebuild them. The cost is small, but watch the timing rows and the intermittent sound_twin 'resources still in use' warning, which also shows on the base (rerun it alone on base first).
- The sketch-lint.test.mjs pins at 1093 and 1095 must change shape (value read to call read). The PR text must say this follows the move and loosens no check, because the inline-value parser keeps its synthetic tests.
- File-level overlap: H3 (display half of game.gd, including set_motion_statics, called at test_batch_reset_test.gd:105, and probably settings_pages.gd as the one UI caller) and S9 (audio lookups in quiet_gun.gd:110, world_fx.gd:125 and settings_pages.gd:232). T12's edits are an appended static function in those files plus new check blocks in the reset test, so the hunks are separate, but T12 should land first: it is smaller and mechanical, and H3's mover then finds Comfort.reset_for_tests in place. Possible JSON-level overlap with C13 or H3 in scripts/sketch-lint.baseline.json (different rule lists). No overlap with C13's code files or with G30's fast-check scripts unless G30 edits sketch-lint.mjs.

**Not settled.**
- Whether the four new driver preloads load cleanly in a warm batch. Settled only by running Godot; not run here.
- Whether any test relies on EnemyMotion's caches or HarpoonPhysicsRig's meshes surviving from an earlier file in the same batch. No reason found to think so; the shuffled run settles it.
- The exact list of tests sketch:fast picks (the 237 is a path-name grep and may differ from the selector's real graph).
- Whether the Gate accepts one `--base ... --shuffle` call as both the plain call and the shuffled run, or wants them separate.
- What the survey's 'four split owners' meant exactly. Read here as: the driver's call list, the driver's inline writes, owners resetting other owners, and the reset test's mirror preload list. Only the first two are fixed in this slice.
- Whether H3 also edits settings_pages.gd and test_batch_reset_test.gd: inferred from its row (one UI caller; the motion statics sit in the display half), not from its scope.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- scripts/sketch-lint.mjs lintL12 (FAULT_SWITCHES, about line 859): plant_ignore_lines has home src/world/park/footings.gd. A write to it in src is allowed only inside a top-level function matching `^(?:static\s+)?func\s+reset_for_tests\s*\(` in that same file. So Footings' new reset must be named exactly reset_for_tests. Any other name (reset, clear, _reset) is an L12 lint failure. The scope never mentions L12.
- tests/slice3_highdraft_mind_perf_test.gd:346: the check label 'ParkRecipes._reset and ChunkCraft._reset clear static caches' names the wrapper the plan deletes. The scope says the label 'names the call' but does not say to change it. Moving the call at :345 to reset_for_tests() leaves a label that names a deleted function. Line 36 already calls ChunkCraft.reset_for_tests().
- tests/foreman_sync_test.gd:425-429 slices src/presentation/enemy_motion.gd from 'class ShiftOverTag' to 'static func active()' and checks that the text reads no gameplay clock. If EnemyMotion.reset_for_tests() goes inside that range it is scanned too. It would still pass because it reads no clock, but the safe place is beside the static var block (lines 21 or 47-50), outside the slice.
- tests/rescue_cage_asset_test.gd:122-135 hashes the bodies of ready_now(), gauge(), terms() and fire() in src/world/rescue_site.gd (GAMEPLAY_PINS, SHA-256). The new reset_for_tests must sit as its own top-level function and must not be placed inside or between the lines of a pinned body.
- tests/unit/comfort_owner_case.gd (STATIC_COPY and FIELD_COPY over src and tools), tests/unit/world_reach_ins_case.gd:62 (only sim_clock.gd declares threaded_in_bot_runs) and tests/unit/flash_comfort_case.gd scan folders and see the new owner functions. I checked their patterns: assignments inside a static func reset_for_tests match none of them. They are not breakers, but the fast check will pick them.

**Claims in the scope that are wrong.**
- '16 direct writes into the statics of 15 other files' (in the 'why' text): the 16 writes go into 14 files (Comfort, FlashGuard, SimClock x2, Glyphs, SettingsPages, StageLocks, EnemyMotion, EnemyClips, WorldFx, Footings, RescueSite x2, MusicRows, HighdraftFx, QuietGun). WorldFxWord.quiet(false) is a call, not a write, and makes the 15th owner. The scope's own searches entry says '16 into 14', so only the summary is off.
- test_batch_reset_test.gd 'already checks RescueSite': it dirties and checks only RescueSite.model_path (lines 127 and 350). RescueSite.scarf_path, which the driver also resets, is neither dirtied nor checked. Part 1's pin list misses it.
- 'adds about 45 lines of small owner functions': 15 new static functions, each a declaration, one or two body lines and two blank separator lines, plus EnemyMotion's four extra lines, come to about 70-75 added lines in src. The driver nets about +6 (minus 17 writes, plus 15 calls, plus 4 calls, plus 4 preloads). The net is about +75, not +45 - 17.

**Overlap with the unit in flight.**
- H3 (CORE-19, display half of src/game.gd): T12 edits tests/test_batch_reset_test.gd, whose line 105 calls Game.set_motion_statics(true), which sits in H3's display half (game.gd:1107). T12 also edits src/ui/settings_pages.gd, probably H3's one UI caller. T12 changes only an appended function there and new check blocks in the test, so the hunks are apart. T12 should land first, since it is small and mechanical; H3 then rebases and moves the line-105 caller.
- S9 (SOUND-06, one way to look up audio): S9 probably edits src/presentation/quiet_gun.gd:110 (_audio()), src/presentation/world_fx/world_fx.gd:125 and src/ui/settings_pages.gd:231 (_set_bus uses game.audio()). T12 only adds a static reset_for_tests near the static var lines, so the hunks are apart. Either can go first; T12 first is simplest.
- C13 (LEAD-228): no shared code file. None of T12's 20 src and test files, and not the driver, loads boss/hazard.gd or boss/boss_attacks.gd (checked with grep). The only possible shared file is scripts/sketch-lint.baseline.json, where C13 may change the L20 list and T12 changes the L14 list. Those are different keys, so a merge conflict is unlikely.
- G30 (LEAD-219): no overlap, unless G30 edits scripts/sketch-lint.mjs or scripts/sketch-lint.test.mjs, which T12 changes only at test lines 1093 and 1095 (and lint.mjs only if the optional guard is taken).

**The plan the check recommends.** The scope holds and its approach is the least-layer one. I re-ran the checks at da7617bcd and they agree: _reset() has 68 reset_for_tests calls, 3 _reset, one each of reset, clear_force, reset_ally, reset_prewarm, reset_drain and quiet, and 20 `Alias.x =` writes (4 Engine.*, so 16 to move). The driver has 91 preloads. There are 435 static var lines in 160 files. The L14 baseline has 178 keys and L21 has 1. Ninety-three static reset functions exist. Of those, only HarpoonPhysicsRig.reset_for_tests, the three clear_cache methods and GrappleRig._reset are in files the driver never loads; the other misses (consumables, companion, loop_tally, meta_options) are in files with no static var. The 17 dropped keys are also correct: harpoon x8, enemy_motion x4, world_fx_word x2, deck_fx:_cache, crafted_ball_gear:_mesh_cache and weapon_rig_fx:_mesh_cache. deck_fx's three *_sos arrays stay, because clear_cache does not match resetFuncName and no value reaches them.

If the Gate wants the least code first, parts 3 and 4 make a whole slice on their own:
- wire the four uncalled resets
- give EnemyMotion and WorldFxWord a reset_for_tests
- drop World23ChunkCraft._reset

That slice gets all 17 baseline drops for about +20 lines. It leaves out the widely loaded comfort, flash_guard, glyphs and settings_pages, which shrinks the fast-check reach. The 16-write move (part 2) would then be slice 2. If one writer does both, keep the scope's order.

The optional guard (part 5) is worth taking in place of the two value pins: it asserts that no live driver entry has values, which is stronger than either pin. Part 6 (AGENTS.md) is the Gate's call.

What I could not settle: whether the four new driver preloads load cleanly in a warm batch, since I did not run Godot (weapon_rig_fx also pulls in ball_looks and shot_bits), and the real test list sketch:fast will pick.

**What the brief must carry.**
- Footings.reset_for_tests must be spelled exactly `static func reset_for_tests() -> void:`. lintL12 allows a write to the fault switch plant_ignore_lines only inside reset_for_tests in src/world/park/footings.gd. For all 15 owners use the one name, reset_for_tests.
- WorldFxWord.reset_for_tests must assign `_hushed = false` and call `_live.clear()` directly. It must not call quiet(false): L14's strictResets follows same-file calls and would read `_hushed = on` and `_live = _live.filter(...)`, and those values do not match the declared false and [], so the two keys would not leave the baseline. Leave PickQuiet.reset_for_tests' own quiet(false) call alone.
- Each owner's reset value must be the declared initializer, written the same way, because resetMatchesDeclared compares normalised text: RescueSite `model_path = MODEL` and `scarf_path = SCARF`, HighdraftFx `shader_dir = SHADER_DIR`, QuietGun `housing_path = HOUSING`, Glyphs `device = "kbm"`, StageLocks `active = true`, WorldFx `current = null`, MusicRows `stem_dir = ""`.
- Part 1 pin: also dirty and check RescueSite.scarf_path (expect RescueSite.SCARF); it is not checked today. For WorldFx.current, add a plain Node3D under root and assign it, rather than an orphan Node3D.new(), so the pin leaks no object at exit (teardown noise). Run the pin on the unchanged code and see it pass before any move.
- In the reset test, prefer the public reads where they exist: DeckFx.cache_size() == 0 and EnemyMotion.live_tag_count() == 0. Read _mesh_cache, the harpoon fields and WorldFxWord._live only where there is no public query; the test already reads privates such as UiFonts._faces.
- tests/slice3_highdraft_mind_perf_test.gd:345-346: change the call to ChunkCraft.reset_for_tests() and change the label's 'ChunkCraft._reset' to 'ChunkCraft.reset_for_tests' in the same commit as the wrapper delete. Only the label wording changes; the check expression stays.
- Place EnemyMotion.reset_for_tests outside the 'class ShiftOverTag' to 'static func active()' slice that foreman_sync_test.gd:425 scans, for example right after the static vars at lines 47-50 but before the class, or after active(). Place RescueSite.reset_for_tests as a separate top-level function, away from the GAMEPLAY_PINS bodies hashed by rescue_cage_asset_test.gd.
- scripts/sketch-lint.test.mjs:1093 and :1095: replace each value pin with two assertions, `resets.get(rel).calls.has("reset_for_tests")` and `resets.get(rel).values.size === 0`, for src/core/sim_clock.gd and src/world/rescue_site.gd. The PR text must say the inline-value parser keeps its synthetic tests at about lines 1159, 1212 and 1315, so no check is loosened. If part 5's guard is taken, it replaces both.
- Edit the L14 list in scripts/sketch-lint.baseline.json by hand, removing exactly the 17 keys lint reports as 'no longer offends'. Do not run --write-baseline. The live test 'L14 passes the checked-out core-loop src tree against baseline' (sketch-lint.test.mjs about line 1085) fails on any stale or extra key.
- Before the long run, boot one warm batch (for example `npm run sketch:fast -- --test test_batch_reset_test`) to catch a preload or load error from the four new driver preloads (harpoon_physics_rig, deck_fx, crafted_ball_gear, weapon_rig_fx), since such an error would break every batch. That call does not replace the plain call.
- Checks: one `npm run sketch:fast -- --base origin/entropy/gate --shuffle`. In scripts/sketch-fast.mjs, --shuffle only reorders lanePlan.parallel and does not change which tests are picked, so this one call serves as both the plain call and the shuffled run, if the Gate agrees. Run it with the nohup and caffeinate wait from writer rule 8. Also run npm run sketch:lint, node --test scripts/sketch-lint.test.mjs, npm test, node scripts/ci/format-changed.mjs --base origin/entropy/gate, and npm run lint:js. Add check:docs and check:project only if AGENTS.md is edited.
- List GrappleRig._reset() (`pass`, one test caller at grapple_muts_test.gd:362) in the report as a delete candidate. Do not delete it. Add no comments.
