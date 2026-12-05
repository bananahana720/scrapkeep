# Scope of unit C35, round 68

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C35: Static material caches under src are cleared between test files (first slice: the lead's eight material-cache files minus C33's foreman.gd, plus the four modules the driver already resets that skip a render cache)

**Why.** LEAD-149's recheck is right. `git grep -n -P '^\s*static var \w*(?i:material)\w*' TIP -- sketches/core-loop/src` prints 18 lines in 17 files, and 8 of those files have a material static that nothing resets: boss.gd, combat.gd, foreman.gd, ball_looks.gd, companion_body.gd, landmark_proxy.gd, site_markers.gd and world_fx_kit.gd. All 8 are in the L14 baseline (127 entries). Across all of src, about 47 static vars that hold a material, mesh, shader or texture are never reset. These caches really do leak between warm-batched test files. One example is `WorldFxKit.set_clear(center)`, which writes `clear_center` into every cached material, so one file's clear centre reaches the next file. Some caches also hold dead source meshes and textures as keys (`BallLooks._inside` and `_enamels` are keyed by Mesh, `MindHand._rim_masks` by Texture2D). Prior units T13 and T17 fixed this same pattern. I tried the plan on a scratch copy at the tip: lint goes from 17 `no longer offends` findings to pass, and L14 drops from 127 to 110. The C7 guard notes are already closed and need no work. `tests/unit/core_palette_colours_case.gd` has fixture controls for "a material built in a function" and "a material held in a constant", and commit fff8ea41a makes the palette pixel pins check only on macOS arm64. That platform read now sits in T54's files.

**Files it would change.**
- sketches/core-loop/src/boss/boss.gd
- sketches/core-loop/src/combat/combat.gd
- sketches/core-loop/src/combat/mind_hand.gd
- sketches/core-loop/src/combat/threat_grammar.gd
- sketches/core-loop/src/presentation/ball_looks.gd
- sketches/core-loop/src/presentation/companion_body.gd
- sketches/core-loop/src/presentation/ink_outline.gd
- sketches/core-loop/src/presentation/landmark_proxy.gd
- sketches/core-loop/src/presentation/site_markers.gd
- sketches/core-loop/src/presentation/world_fx/world_fx_kit.gd
- sketches/core-loop/src/world/park/park_terrain.gd
- sketches/core-loop/tools/test_batch_driver.gd
- sketches/core-loop/tests/test_batch_reset_test.gd
- scripts/sketch-lint.baseline.json

**Searches it ran.**
- git grep -n -P '^\s*static var' TIP -- sketches/core-loop/src -> 385 lines
- git grep -n -P '^\s*static var \w*(?i:mat|mesh|shader|tex|mask|ramp|icon|sky|skies|lens|stripe|outline|glow|enamel|paint|look|finish|piece|rock|flat|wet|block)\w*\b|^\s*static var \w+\s*:\s*(Array\[)?\w*(Material|Mesh|Texture|Shader|Image)' TIP -- sketches/core-loop/src -> 132 lines. Checked against the L14 baseline: 86 are reset; 47 are not, of which 44 are real render caches (CUTAWAY_SHADER is a String, _warned_empty_mesh is a flag, activities _wall is a PhysicsMaterial). I read each use of 16 more ambiguous baseline entries: bake_look _twins, highdraft_finishes _pieces, title_intro_player _finishes, ending_sequence _highdraft_skies and activity_view _shared hold materials; icons _cache, codex_style _icons, mind_hand _rim_masks and threat_grammar Painter._stripes hold textures; recipe_props _pieces and radio_cache _parts hold meshes
- git grep -n -P '^\s*static var \w*(?i:material)\w*' TIP -- sketches/core-loop/src -> 18 lines in 17 files; 8 files unreset (the recheck's 8)
- scripts/sketch-lint.baseline.json at TIP: L14 has 127 entries, L21 has 1 (tests/support/teardown_noise.gd:_line)
- git show TIP:sketches/core-loop/tools/test_batch_driver.gd: _reset() at line 178 calls about 90 owner resets; InkOutline, MindHand, Threat and ParkTerrain are already called but their resets skip _shaders, _rim_masks, Painter._stripes and _patch_noise
- git grep -n -P '\.(_pickup_materials|_exposure_mesh|_exposure_material|_arc_mark_mesh|_canopy_material|_enamels|_painted_materials|_rim_masks|_stripes|_patch_noise)\b|...' TIP -- tests tools src -> 0 hits (no test reads these caches directly)
- git grep -l -P 'test_batch_driver' TIP -- sketches/core-loop/tests -> 3 files (buff_ledger_test, dev_boundaries_owners_test, test_batch_reset_test)
- Preload-closure script (node, on a scratch archive) from test_batch_driver.gd: of the 7 new preloads only src/boss/boss.gd is not already loaded by the driver's graph (576 of 812 scripts already are)
- Tests naming each slice file: boss 12, combat 28, ball_looks 5, companion_body 5, landmark_proxy 0, site_markers 5, world_fx_kit 3, ink_outline 5, mind_hand 8, threat_grammar 69, park_terrain 15
- Scratch trial: applied the planned resets and driver lines, then ran node scripts/sketch-lint.mjs --sketch core-loop -> exactly 17 'no longer offends' findings; after dropping those 17 keys -> 'sketch-lint pass: 0 findings ... L14=110'
- git log at TIP on tests/palette_materials_pin_test.gd -> fff8ea41a 'Check the palette pixel pins only on macOS arm64' (C7 pin note already closed)

**Parts.**
- **1. New owner resets (7 files).** Add `static func reset_for_tests() -> void:` right under each cache's declaration, with no comments. boss.gd: `_pickup_materials.clear()`; put it at the top near line 33 and keep `_spawn_pickup` untouched so BASE_LOGIC_SHA in tests/boss_pickup_asset_test.gd holds. combat.gd: `_exposure_mesh = null`, `_exposure_material = null`, `_arc_mark_mesh = null`. ball_looks.gd: `_shaders.clear()`, `_inside.clear()`, `_enamels.clear()`, `_canopy_material = null`. companion_body.gd: `_painted_materials.clear()`. landmark_proxy.gd: `_materials.clear()`. site_markers.gd: `_materials.clear()`, `_meshes.clear()`. world_fx_kit.gd: `_materials.clear()`.
- **2. Fill the gaps in four existing resets.** ink_outline.gd reset_for_tests gets `_shaders.clear()`. mind_hand.gd reset_for_tests gets `_rim_masks.clear()`. threat_grammar.gd reset_for_tests gets `Painter._stripes.clear()`. park_terrain.gd reset_for_tests gets `_patch_noise = null`. None of these needs a driver change.
- **3. Register the seven new resets in the driver.** tools/test_batch_driver.gd gets 7 preloads (Boss, Combat, BallLooks, CompanionBody, LandmarkProxy, SiteMarkers, WorldFxKit; these names match the existing preloads elsewhere and clash with no class_name) and 7 `X.reset_for_tests()` calls in `_reset()`.
- **4. Shrink the L14 baseline.** Delete these 17 lines by hand; do not reformat the file. boss.gd:_pickup_materials; combat.gd:_arc_mark_mesh, _exposure_material, _exposure_mesh; mind_hand.gd:_rim_masks; threat_grammar.gd:_stripes; ball_looks.gd:_canopy_material, _enamels, _inside, _shaders; companion_body.gd:_painted_materials; ink_outline.gd:_shaders; landmark_proxy.gd:_materials; site_markers.gd:_materials, _meshes; world_fx_kit.gd:_materials; park_terrain.gd:_patch_noise. L14 goes from 127 to 110.
- **5. Red-first leak test.** In tests/test_batch_reset_test.gd, following the existing plant-then-`driver._reset()` pattern (as with ModelFile._held and HarpoonPhysicsRig), add the 7 missing preloads (MindHand, Threat, ParkTerrain and InkOutline are already there). Plant one entry in each of the 17 caches, e.g. `Boss._pickup_materials["__probe__"] = ShaderMaterial.new()`, `Combat._exposure_mesh = ArrayMesh.new()`, `BallLooks._inside[probe_mesh] = 0.5`, `Threat.Painter._stripes["__probe__"] = ImageTexture.new()`, and call `ParkTerrain.patch_noise()`. Check before the reset that each is planted, call driver._reset(), then check each module's caches are empty or null, with one labelled check per module. Commit the checks first and record them red on the unchanged src in the PR text, then commit parts 1 to 4 and show them green. Also show the standing guard: on a scratch copy, removing one new clear (e.g. landmark_proxy) turns both the check and `npm run sketch:lint` (L14) red.

**Left, with reasons.**
- C33's caches: enemy.gd _plate_shaders and _frame_mask, foreman.gd _sync_ring_mesh and _sync_ring_material. foreman.gd is one of the lead's 8 files; it can follow once C33 lands.
- C34's cache: world/activities.gd _find_wet, _interior_block and _wall (a PhysicsMaterial), plus _parts and _shared_graphs.
- Slice 2, to file as a new lead: 22 more files of render caches with no reset. They are bolts.gd _outline_shader, netcaster.gd _net_shader, plated_brute.gd _mask, warden_look.gd _seam_shader, warden_reactor.gd _sheet_shader, bake_look.gd _ramp/_lift/_twins, bake_warm.gd _kept/_glows, codex_style.gd _icons, crew_lamp_field.gd _lens, fx_library.gd _shaders/_meshes, highdraft_finishes.gd _pieces, recipe_props.gd _pieces, set_dressing.gd _broken_rock, title_intro_player.gd _finishes, world_fx_cable.gd _shader, ending_sequence.gd _highdraft_skies, icons.gd _cache, wordmark.gd _texture, activity_view.gd _shared, model_kit.gd _flat and radio_cache.gd _parts. bake_look _twins, highdraft_finishes _pieces and title_intro_player _finishes are keyed by a source material's instance id, so they are the leakiest; do those first. Leave bake_warm.gd's _held and _warm in that lead too: they track threaded loads that may still be in flight.
- Not caches, so out of this unit: ball_looks.gd CUTAWAY_SHADER (a static String set from a const resource), the warn-once flags companion_body _warned_empty_mesh and mind_hand _warned_models, and the physics shapes in dispatcher.gd and roster_dig.gd.
- park_recipes.gd's _anchor_fit, _anchor_fit_read and _anchor_hulls are data, not render caches, and they belong to the W12 candidate.
- C7 guard notes: already done by T7 (fixture controls in core_palette_colours_case.gd; commit fff8ea41a on the pin). Nothing to do; the palette pin's platform read is now in T54's files.
- The other LEAD-149 items (contraption builders guard gaps, the dated notes in tests) are not in this brief; I did not check them.

**Done looks like.** The 17 caches in the 11 src files are cleared by their owner's `reset_for_tests()`, and `_reset()` in the batch driver calls all of them (7 new calls). The 17 L14 baseline keys are deleted (127 to 110) and `npm run sketch:lint` passes. In tests/test_batch_reset_test.gd, the new plant-and-check rows were shown red on the unchanged src and are green after. No comment is added, no test expectation is changed, and nothing a player sees or hears changes (each cache rebuilds the same resource on its next call). One plain `npm run sketch:fast -- --base origin/entropy/gate` passes, plus `npm run sketch:lint` and `npm test`.

**Focused tests.**
- sketches/core-loop/tests/test_batch_reset_test.gd
- sketches/core-loop/tests/buff_ledger_test.gd
- sketches/core-loop/tests/dev_boundaries_owners_test.gd
- sketches/core-loop/tests/boss_pickup_asset_test.gd
- sketches/core-loop/tests/ink_outline_test.gd
- sketches/core-loop/tests/ball_looks_test.gd
- sketches/core-loop/tests/companion_body_test.gd
- sketches/core-loop/tests/customization_presentation_test.gd
- sketches/core-loop/tests/site_markers_test.gd
- sketches/core-loop/tests/world_fx_dressing_test.gd
- sketches/core-loop/tests/mind_hand_surface_test.gd
- sketches/core-loop/tests/telegraph_tape_look_test.gd
- scripts/sketch-lint.test.mjs (the L14 test that lints the checked-out tree against the baseline)
- npm run sketch:fast -- --shuffle (the AGENTS.md batch-cleanup rule)

**Risks.**
- File clash with T55: T55 (LEAD-393) adds cases to tests/test_batch_reset_test.gd, the file this unit's red-first test belongs in, and it may also touch tools/test_batch_driver.gd. Recommend T55 lands first, then C35. If both must run in round 68, C35 needs its own new test file, which repeats the batch-reset scaffolding; I advise against that.
- File clash on scripts/sketch-lint.baseline.json: held unit C34 is named as its owner. C35 should land before C34 starts, or C34 rebases. The W12 candidate (park anchor field in its own file) will very likely edit the same baseline, because park_recipes.gd's _anchor_fit, _anchor_fit_read and _anchor_hulls are L14 keys, and it may also need a reset line in test_batch_driver.gd. Two of these units cannot own the baseline in one round.
- Preloading src/boss/boss.gd in the driver loads one script the driver's graph did not load before (by my preload-closure approximation). Its only static is `_pickup_materials := {}`, so the risk is low, but the shuffled batch run should confirm it.
- combat.gd is on the scrapkeep-verify-formal list (combat's queues). A static test reset touches no queue, so no model change is needed; the writer should say so in the PR.
- Clearing a cache while another static still holds its old resource would split them. I checked world_fx_kit, the case where this matters (set_clear walks every cached material): no other static in src holds kit materials, and each slice module clears its linked caches together (combat's mesh and material, ball_looks' shaders and canopy, site_markers' materials and meshes).

**Not settled.**
- I did not run Godot. I settled lint acceptance only (scratch lint pass, L14 110). The new test rows have not run, and the claim that no batch-order-dependent test relied on a warm cache is backed only by finding zero direct readers and by the shuffle rule.
- The preload closure is an approximation (preload, extends path and class_name mentions), not Godot's real load order.
- T55's and W12's exact file lists are not in the pool or units.tsv at the tip, so their overlap is inferred from their titles and LEAD-393.
- Whether slice 2 (22 files) should be folded into this unit: it is mechanical and might fit one writer, but it would roughly double the review surface and the tests sketch:fast picks.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- The widened resets are also called in the middle of test files, not only by the driver. `git grep -n -P '(InkOutline|MindHand|Threat\w*|ParkTerrain)\.reset_for_tests\(' TIP -- sketches/core-loop` (driver lines left out) prints 12 lines. InkOutline: tests/ink_outline_test.gd lines 21, 33, 275, 299 and 317, and tests/borderlands_look_test.gd lines 49 and 56. Threat: tests/colour_cvd_test.gd lines 90 and 100, tests/telegraph_tape_look_test.gd line 74, and tests/unit/combat_helper_owners_case.gd lines 103, 109 and 111 (C33 owns that file; C35 only runs it, it does not edit it). I read each one. None compares an InkOutline `_shaders` shader or a Painter `_stripes` texture across a reset. ink_outline_test compares `shader.code`. combat_helper_owners_case line 107 compares `mat.albedo_texture == Threat.Painter.stripe_texture()` after the reset, and that still holds because both come from the cache after it is rebuilt. Nothing breaks, but borderlands_look_test, colour_cvd_test and the unit runner for combat_helper_owners_case belong in the focused list.
- Changing src/boss/boss.gd makes sketch:fast run scripts/registry-refs.test.mjs (scripts/sketch-fast.test.mjs line 1864 names boss.gd as a registry loader). It is harmless, because a reset adds no registry reference, but it will appear in the run.
- Nothing in src calls these resets at runtime. `git grep -n -P 'reset_for_tests\(' TIP -- src tools`, leaving out declarations and the driver, finds only parts.gd:302 and craft_showcase_assembly.gd:396, and neither is a slice module. The only dynamic call is the driver's W50 hooks `has_method`. So the wider resets change nothing a player sees.

**Claims in the scope that are wrong.**
- (none)

**Overlap with the unit in flight.**
- T55, a round-68 candidate: LEAD-393 adds a negative case to tests/test_batch_reset_test.gd and fixes labels there, so T55 owns that file. That is the same file C35's part 5 writes. T55 does not need tools/test_batch_driver.gd, because LEAD-393 only tests the driver's existing extends_line regex.
- W12, a round-68 candidate (WORLD-11, the park anchor field moving to its own file): world.md lines 221-222 name tools/test_batch_driver.gd, to register park_anchors.gd's reset, and say test_batch_reset_test.gd covers it. Moving park_recipes' L14 keys (_anchor_fit, _anchor_fit_read, _anchor_hulls) to a new path also edits scripts/sketch-lint.baseline.json. W12 and C35 cannot both own the driver and the baseline in one round.
- C34 is held and is named owner of scripts/sketch-lint.baseline.json. Its scope notes that the Gate rebuilds the baseline with --write-baseline at each merge. C34 edits the L20 section and C35 deletes 17 lines in the L14 section, so the merge is textually clean. Ownership still clashes under this round's no-shared-file rule, so C35 should land before C34 starts, or C34 rebases.
- No planned file is on an in-flight list. C32, C33, T53 and T54 own none of the 11 src files, the driver or the baseline. T54's scope only reads test_batch_reset_test.gd (its OS check at line 612) and does not change it. C34's scope names test_batch_driver.gd only as a caller of FoleyAudio and does not list it as a file it changes.

**The plan the check recommends.** Keep parts 1 to 4 as scoped. I replayed them on a scratch archive of the tip: `node scripts/sketch-lint.mjs --sketch core-loop` printed exactly 17 'no longer offends' findings, matching the scout's figure, and nothing else under L14 or L21. Part 5 should depend on which other units run this round.

(a) If T55 runs in round 68, drop part 5. Use the L14 lint as the test shown red: commit 1 deletes the 17 baseline keys, and `npm run sketch:lint` plus scripts/sketch-lint.test.mjs ('L14 passes the checked-out core-loop src tree against baseline...') then fail with 17 L14 findings, which go in the PR text. Commit 2 adds the resets and the driver lines, and both turn green. L14 already enforces per variable that the driver registers the owner's reset and that the reset clears that variable, so this proves the same wiring and adds no code. C35 then shares no file with T55.

(b) If T55 lands first, or is not in this round, keep the runtime rows but make them smaller. For the four modules the driver already resets, add a clause to the existing check instead of a new check: Threat at line 317 (`and Threat.Painter._stripes.is_empty()`), ParkTerrain at line 326 (`and ParkTerrain._patch_noise == null`), and the matching checks for MindHand (line 303) and InkOutline. Add one plant line and one check per new module for the 7 new owners.

Either way, C35 and W12 should not share a round. Both need test_batch_driver.gd and the baseline. Land C35 first, because it is smaller and mechanical, and W12 rebases onto the 7 new driver lines. Order: T55, then C35, then W12, then C34. If only one of C35 and T55 can run, run C35 with option (a).

**What the brief must carry.**
- boss.gd: the new `static func reset_for_tests() -> void:` must sit directly under `static var _pickup_materials := {}` (line 33), above `func _spawn_pickup`. tests/boss_pickup_asset_test.gd hashes the text from `func _spawn_pickup` to the next `\nfunc ` after the canister mesh line. A `static func` placed between them falls inside that span and changes BASE_LOGIC_SHA (hard limit 6). Do not re-record the SHA.
- Every new reset declares `-> void`. Each one clears or nulls only its own file's caches: boss _pickup_materials; combat _exposure_mesh, _exposure_material and _arc_mark_mesh; ball_looks _shaders, _inside, _enamels and _canopy_material; companion_body _painted_materials; landmark_proxy _materials; site_markers _materials and _meshes; world_fx_kit _materials. The four existing resets gain one line each: InkOutline `_shaders.clear()`, MindHand `_rim_masks.clear()`, Threat `Painter._stripes.clear()`, ParkTerrain `_patch_noise = null`. Leave CUTAWAY_SHADER, _warned_empty_mesh and _warned_models alone; they are not caches.
- Driver: 7 preloads named Boss, Combat, BallLooks, CompanionBody, LandmarkProxy, SiteMarkers and WorldFxKit. No class_name in the tree uses these names (`git grep -P '^class_name\s+(Boss|Combat|...)\b'` gives 0 of 25). Add 7 `X.reset_for_tests()` lines in `_reset()`. Delete the 17 L14 keys by hand, to take L14 from 127 to 110. Do not reformat the JSON, and do not run --write-baseline over the C34 or W12 sections.
- Focused tests: add tests/borderlands_look_test.gd, tests/colour_cvd_test.gd and the tests/unit runner that loads unit/combat_helper_owners_case.gd. These call the widened InkOutline or Threat resets mid-file. Also expect scripts/registry-refs.test.mjs in the sketch:fast run because boss.gd changes.
- Order and ownership: name which option for part 5 applies, (a) lint red-first or (b) compact rows in tests/test_batch_reset_test.gd, depending on whether T55 runs this round. State that C35 lands before W12 (shared driver and baseline) and before C34 (baseline).
- PR text: combat.gd is on the scrapkeep-verify-formal list, and the new static reset touches no queue, so no model changes. Nothing a player sees changes, because no src or tools code calls these resets (only the driver and tests do). Each cache rebuilds the same resource on its next call.
- Pool bookkeeping for the Gate: LEAD-149 stays open after C35 for the contraption builders guard gaps and the dated notes; the sluice field is LEAD-140's. The two C7 items are already done (core_palette_colours_case.gd lines 29-30 have the function and constant fixture controls; commit fff8ea41a added the arm64 pin). File a new lead for foreman.gd's _sync_ring_mesh and _sync_ring_material, to follow C33, and one for the 22-file slice 2. In slice 2, bake_look _twins, highdraft_finishes _pieces and title_intro_player _finishes are keyed by instance id, so do them first.
