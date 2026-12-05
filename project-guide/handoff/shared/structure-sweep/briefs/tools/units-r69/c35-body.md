**Why.** Eighteen static material, mesh and shader caches in eleven files under `src/` are never cleared between warm-batched test files, so one file's built resources carry into the next. `WorldFxKit.set_clear` writes into every cached material, and `BallLooks._inside` and `_enamels` stay keyed by meshes the previous file freed. AGENTS.md says each such static must reset in its owner's `reset_for_tests()`, which the driver's `_reset()` calls. All 18 are listed as known offences in the L14 list of `scripts/sketch-lint.baseline.json`. This is LEAD-149's item "material caches never cleared between test files". At `cb39fa02b`, `git grep -n -P '^\s*static var \w*(?i:material)\w*' -- sketches/core-loop/src` still finds 8 files where nothing resets the cache.

**The parts, as the check settles them.** In each of these 8 files, add one `static func reset_for_tests() -> void:` with no comment. It clears only that file's caches:
- `src/boss/boss.gd`: `_pickup_materials.clear()`, directly under line 33. That is above `func _spawn_pickup`, so `BASE_LOGIC_SHA` stays unchanged.
- `src/combat/combat.gd`: set `_exposure_mesh`, `_exposure_material` and `_arc_mark_mesh` to `null`, under line 2839.
- `src/combat/foreman.gd`: set `_sync_ring_mesh` and `_sync_ring_material` to `null`, under line 66.
- `src/presentation/ball_looks.gd`: `.clear()` on `_shaders`, `_inside` and `_enamels`, and `_canopy_material = null`.
- `companion_body.gd`: `_painted_materials.clear()`.
- `landmark_proxy.gd` and `world_fx/world_fx_kit.gd`: `_materials.clear()`.
- `site_markers.gd`: `_materials.clear()` and `_meshes.clear()`.

Add one line to each of three existing resets: `ink_outline.gd` gets `_shaders.clear()`, `mind_hand.gd` gets `_rim_masks.clear()` and `threat_grammar.gd` gets `Painter._stripes.clear()`.

In `tools/test_batch_driver.gd`, add 8 preloads (Boss, Combat, Foreman, BallLooks, CompanionBody, LandmarkProxy, SiteMarkers, WorldFxKit). Add their 8 `reset_for_tests()` calls after `VoiceSynth.reset_for_tests()`.

Pin first, in `tests/test_batch_reset_test.gd`. Add the same 8 preloads. Find the setup block by the text `MindHand.model_path = "res://missing_hand.glb"` and fill each of the 18 caches there, for example `Combat._exposure_mesh = ArrayMesh.new()`. After the next `driver._reset()`, add 11 new `t.check` rows, one per module, each asserting that its caches are empty or null. Change no existing row or label. Run the test with headless Godot (`HOME` set to `artifacts/local/mac-home`) on the unchanged code and paste the 11 red rows into the pull request. Then run `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline` and commit the test, the code and the rewritten baseline together, so no commit fails `npm run sketch:lint`. Against your base, the baseline's diff must be exactly the 18 L14 deletions (127 to 109 on your base), with nothing added. Report the real counts. Any other change means stop and report `BLOCKED`.

Prove the guard: replace landmark_proxy's `_materials.clear()` with `pass` (deleting the only line of a function leaves an empty body, which Godot refuses to parse). The LandmarkProxy row and `npm run sketch:lint` must both go red. L14 checks each key exactly, and the row checks that the cache is empty. Then restore the file with `git checkout`.

Show the old entries are gone: in the baseline, `git grep -c -E 'boss.gd:_pickup|combat.gd:_(arc|exposure)|foreman.gd:_sync_ring|_rim_masks|threat_grammar.gd:_stripes|ball_looks.gd:_[a-z]|_painted_materials|ink_outline.gd:_shaders|landmark_proxy.gd:_materials|site_markers.gd:_m|world_fx_kit.gd:_materials' -- scripts/sketch-lint.baseline.json` prints nothing and exits 1. In the driver, `git grep -c -P '^\s+(Boss|Combat|Foreman|BallLooks|CompanionBody|LandmarkProxy|SiteMarkers|WorldFxKit)\.reset_for_tests\(\)' -- sketches/core-loop/tools/test_batch_driver.gd` prints 8.

Leave these alone:
- `_patch_noise`, because W13 changes `park_terrain.gd`.
- The warn-once flags `_warned_models` and `_warned_empty_mesh`.
- `CUTAWAY_SHADER`, which is a String.
- `enemy.gd`. `_plate_shaders` keeps a shader alive on purpose, and a test reads `enemy.gd`'s source.
- The caches left for a later round.

Clearing `_stripes` is safe for the five readers that compare against `stripe_texture()`, because no material they hold outlives a reset.
