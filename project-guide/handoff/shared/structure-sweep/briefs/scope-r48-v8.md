# Scope of unit V8, round 48

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** V8: six material factories with overlapping jobs (VM-11). First slice: send the three copied jobs through the helper that already owns each one (CraftLookdev.enrich_standard_pbr, CraftLookdev.duplicate_preset, CraftPropMeshes.weather_existing_material). A new material pin test proves every material comes out property-for-property the same.

**Why.** The six factories do not do one job, so they should not be merged. Each builds a different material: plate texture plus grain versus painted texture plus a micro normal, and the in-file wear shader versus the master preset shader. Merging any two would change pixels. Inside them, though, three helper jobs are copied by hand, and each copy is exactly the same as a helper that already exists.

(a) make_weathered_pbr (craft_lookdev.gd:298) gives the same result as building a fresh StandardMaterial3D, setting albedo, roughness, metallic and emission, and calling enrich_standard_pbr(mat, normal_scale, triplanar_scale). That function sits 27 lines below. On a fresh material its three `== null` guards are all true.

(b) Ten places duplicate and rename a preset by hand, which is what CraftLookdev.duplicate_preset (:105) already does: craft_shader_material's lines 276-278, camp _sandstone_shader_mat's lines 312-314, and the five craft_showcase_assembly _get_*_material getters (lines 199-203, 253-257, 280-284, 369-373, 387-391). duplicate_preset already has 35 callers (experimental_setpiece 14, world23 21).

(c) The "surface_grain + neutral rusted plate + triplanar 1/tile_m" block is copied in weathered_material (craft_prop_meshes.gd:30-36) and brindle_armour_material (enemy_boss_craft.gd:299-304). It is the same as CraftPropMeshes.weather_existing_material (:1172) on a fresh, shaded StandardMaterial3D whenever tile_m >= 0.4. Every weathered_material call passes 1.8 to 3.2, and brindle passes 2.8. The copy in arena_bowl_yard.gd:156-162 matches too.

The slice removes about 34 lines from src. It adds no layer, no static and no new L20 pair. No caller outside these files moves. The material pin test it adds is a lasting guard: no test pins these materials today. mesh_census pins meshes only, and palette_materials_pin_test covers palette_materials.gd only.

**Files it would change.**
- sketches/core-loop/src/presentation/craft/craft_lookdev.gd
- sketches/core-loop/src/presentation/craft_prop_meshes.gd
- sketches/core-loop/src/presentation/craft/enemy_boss_craft.gd
- sketches/core-loop/src/presentation/craft/camp_craft_meshes.gd
- sketches/core-loop/src/presentation/craft/craft_showcase_assembly.gd
- sketches/core-loop/src/presentation/arena_bowl_yard.gd
- sketches/core-loop/tests/support/resource_digest.gd (new, plus its generated .uid)
- sketches/core-loop/tests/palette_materials_pin_test.gd
- sketches/core-loop/tests/craft_materials_pin_test.gd (new, plus its generated .uid)

**Searches it ran.**
- git grep -n -P 'func (weathered_material|salvage_wear_material|craft_shader_material|make_weathered_pbr|enrich_standard_pbr|preset_material)\b' TIP -- sketches/core-loop/src -> 6 definitions: craft_lookdev.gd:130 preset_material, :298 make_weathered_pbr, :325 enrich_standard_pbr; enemy_boss_craft.gd:270 craft_shader_material; craft_prop_meshes.gd:21 weathered_material, :725 salvage_wear_material. make_weathered_pbr and enrich_standard_pbr now live in craft_lookdev; the survey had them in world23_chunk_craft.
- git grep -n -P '^(static )?func \w+\(.*\) -> (StandardMaterial3D|ShaderMaterial|ORMMaterial3D|BaseMaterial3D|Material)\b' TIP -- sketches/core-loop/src -> 163 functions in 79 files (palette_materials 14, enemy_boss_craft 9, craft_lookdev 6, camp_craft_meshes 6, ball_looks 6, world23 5, ...). Most are one-off builders for a single use.
- git grep -c -P '\bweathered_material\(' TIP -- sketches/core-loop -> arena 5, craft_prop_meshes 1 (the definition), hero_assets 2, activities 15, bowl_approach 2, contraptions 10, radio_cache 1, rescue_site 1, stake_devices 6, survey_posts 2, tests/greybox_eradication_test 1. Cache: static _mat_cache, key 'mat:%s:%.2f:%.2f:%.2f:%s:%s:%.2f' over every argument. Sets resource_name craft_<tag>, albedo, roughness, metallic, surface_grain, plate albedo_texture with uv1 1/tile_m, and emission (specular off when roughness >= 0.9).
- git grep -n -P 'weathered_material\(.*,\s*false' TIP -- sketches/core-loop -> 0: no caller passes use_plate=false; 14 pass true positionally (arena 4, contraptions 2, stake_devices 6, survey_posts 2). The smallest tile_m passed is 1.8.
- git grep -c -P '\bsalvage_wear_material\(' -> stakes 1, rescue_site 2 (plus the definition). In-file shader (static _wear_shader); cache _mat_cache key 'wear:...' over every argument. No other factory does this job.
- git grep -c -P '\bcraft_shader_material\(' -> boss 2, requisition 2, dispatcher 2, pit_jaw 1, live_world_actor_craft 11, enemy_boss_craft 9 (8 calls plus the definition), step5_enemy_boss_craft_test 3. Cache _mat_cache, an array key over all 8 arguments. Every preset_id passed is a literal valid id (oxidized_hull_plating, oil_slicked_iron, plasma_conduit_core), so its ShaderMaterial.new() fallback never runs.
- git grep -c -P '\bmake_weathered_pbr\(' -> world23_chunk_craft 3, deflector 1 (plus the definition). No cache.
- git grep -c -P '\benrich_standard_pbr\(' -> deflector 1, kite_drone 1, arena_mind_dress 2, highdraft_scenery 1 (plus the definition). Mutates the material it is given; no cache.
- git grep -c -P '\bpreset_material\(' -> live_run_bridge 1, camp 2, showcase 5, enemy_boss_craft 1, experimental_setpiece 1, craft_lookdev 4 (3 calls plus the definition), craft_lookdev_shader_test 13, craft_pipeline_integration_test 1. Static _cache keyed by the resolved id, plus the flash guard.
- git grep -n -P '\bduplicate_preset\(' -> 35 calls (experimental_setpiece_craft 14, world23_chunk_craft 21) plus the definition
- git grep -n -P 'rusted-salvaged-plate-worn' TIP -- sketches/core-loop/src -> 12 sites; grain+plate copies at craft_prop_meshes:32 and :1180 (the helper), enemy_boss_craft:300, arena_bowl_yard:158, spillway_scenery:543, pilot_gear_kit:599 (uv x2.4, not /), destructibles:806 (world layer)
- git grep -n -P '\b(weather_existing_material|weather_node_materials)\(' -> weather_existing_material: arena_bowl_yard 1 plus 2 internal; weather_node_materials: 7 callers (activities 2, bowl_approach 4, survey_posts 1) plus arena_bowl_yard 1
- scripts/sketch-lint.baseline.json L20 rows: destructibles.gd -> craft_prop_meshes.gd is not baselined, so leave destructibles alone. Every file in this slice is in presentation, so it adds no new upward pair.
- tools/test_batch_driver.gd already resets CraftPropMeshes (253), EnemyBossCraft (254), CampCraftMeshes (258), CraftShowcaseAssembly (261) and CraftLookdev (262); the slice adds no static.
- git grep for the helper names in tests/tools: tests/unit/mesh_fx_owners_case.gd:16 PBR_HELPERS exempts calls inside craft_lookdev.gd, so (a) passes. table_invariants_test's look_texture id scan still finds the plate id (craft_prop_meshes keeps it).
- git grep -l -P 'get_property_list\(\)|get_shader_uniform_list' TIP -- sketches/core-loop/tests -> palette_materials_pin_test.gd has the resource digest walker (_resource/_walk/_hash/_hash_bytes) to reuse
- In-flight branches pushed: c15 and s10 (diff vs merge-base touches none of these files); g33, t15, v7, b11 and e4 are not pushed; none of the seven briefs names any file in this slice

**Parts.**
- **1. Move the resource digest walker to tests/support.** Move _resource, _walk, _hash and _hash_bytes from tests/palette_materials_pin_test.gd unchanged into a new tests/support/resource_digest.gd (extends RefCounted, static funcs only: digest(resource) -> [shape, pixels]). Change palette_materials_pin_test to call it. Its PINS dict stays byte-for-byte the same, which proves the move. Commit on its own.
- **2. Pin every material the slice touches, on unchanged code.** New tests/craft_materials_pin_test.gd (extends SceneTree, same RECORDED_ON 'macOS arm64' shape-and-pixels scheme as palette_materials_pin_test). It covers: every literal argument tuple passed to weathered_material (about 40 tuples; dynamic-colour sites use a sample Palette colour); brindle_armour_material(boss_target.gd SLATE); every craft_shader_material call tuple (the 26 in src) plus quench_vent_material(); make_weathered_pbr with the 3 world23_chunk_craft tuples and the deflector tuple (EventKinds.state_color('will_break'), 0.36, 0.42, same colour, PLATE_GLOW_LIVE, 0.5, 0.34); CampCraftMeshes.sandstone_material() and berm_material(); the five CraftShowcaseAssembly._get_*_material(); and an ArenaBowlYard.new() whose melt_material = StandardMaterial3D.new() has been through _weather_yard_surfaces(), the same shape as slice1_patch_and_w1_craft_test:258. Record the digests on the Mac Studio with the code unchanged and commit.
- **3a. make_weathered_pbr through enrich_standard_pbr.** craft_lookdev.gd:298-322: keep new(), albedo_color, roughness, metallic and the emission block. Delete the albedo_texture, roughness_texture, normal_enabled, normal_texture, normal_scale, uv1_triplanar and uv1_scale lines (309, 311, 313-317), and end with `return enrich_standard_pbr(mat, normal_scale, triplanar_scale)`. Argument mapping: same names, same order. Net -7 lines; no caller changes.
- **3b. Preset duplicates through duplicate_preset.** enemy_boss_craft.gd:276-278 becomes `var mat := CraftLookdev.duplicate_preset(preset_id, "enemy_boss_" + key)`. This drops the never-run `ShaderMaterial.new()` fallback, since all callers pass valid literal ids. camp_craft_meshes.gd:312-314 becomes `var mat := CraftLookdev.duplicate_preset("scorched_concrete", key)`. In each craft_showcase_assembly getter (lines 199-203, 253-257, 280-284, 369-373, 387-391), the base / null check / duplicate / name lines become `var mat := Lookdev.duplicate_preset("<preset>", "<name>")` plus `if mat == null: return null`. duplicate_preset returns null exactly when preset_material does. Net about -14 lines.
- **3c. Grain and plate through weather_existing_material.** craft_prop_meshes.gd:30-36 in weathered_material becomes `if use_plate: weather_existing_material(mat, tile_m)` with `else: PaletteMaterials.surface_grain(mat)` (-3). Exact because maxf(0.4, tile_m) == tile_m for every caller (1.8 to 3.2), the material is fresh and shaded, and its albedo_texture is null. enemy_boss_craft.gd:299-304 in brindle_armour_material becomes `CraftPropMeshes.weather_existing_material(mat, 2.8)`, with a new `const CraftPropMeshes := preload("res://src/presentation/craft_prop_meshes.gd")`. That is presentation loading presentation, with no cycle (craft_prop_meshes loads Palette, PaletteMaterials and HeroSculptor, and HeroSculptor loads only CraftLookdev) (-4). arena_bowl_yard.gd:155-162 becomes `if melt_material != null: PropMeshes.weather_existing_material(melt_material, 5.5)`. melt_material is always a shaded StandardMaterial3D: arena_bowl_dress _slot_material('slag_glow') never sets shading_mode, and the old code already guarded albedo_texture == null (-6).
- **4. Rerun the pins.** craft_materials_pin_test and palette_materials_pin_test pass unchanged after part 3, with no pin edited. Commit 3a, 3b and 3c each on their own. Add no comments.

**Left, with reasons.**
- Merging any two of the six factories. weathered_material (plate texture + surface_grain + grime detail, cached) and make_weathered_pbr (painted_texture + micro normal, uncached) only look alike. salvage_wear_material uses its own in-file shader and parameters. preset_material is the loader the others build on. Merging any pair changes pixels.
- Dropping weathered_material's use_plate parameter. 0 callers pass false and 14 pass true positionally. Writer rule 4 forbids deleting things that only look dead, so list it as a delete candidate. If it were removed later, it would touch stake_devices.gd, which S10 owns.
- spillway_scenery.gd:542-547 (DamDetail grain + plate, tile 6.0). It matches weather_existing_material, but proving it means building the dam scene from its glb inside the pin test. Do it in the next slice, or with a spillway_scenery_test digest.
- destructibles.gd:803-810. It would add a new L20 upward pair (world/destructibles.gd -> presentation/craft_prop_meshes.gd is not in the baseline).
- pilot_gear_kit.gd:594-603. Its uv1_scale is Vector3.ONE * 2.4, and turning that into 1/tile_m risks a float32 last-bit difference.
- PaletteMaterials.solid, hero_assets.material(), camp lantern_bulb_material, ambush_altar.finish: these only look alike (no grain, or different textures and flags).
- The flash-guard and cache boilerplate shared by craft_shader_material, camp _sandstone_shader_mat and the five showcase getters. One cache in CraftLookdev would let sync_flash_guard update those materials at once instead of on their next fetch, a change a player could see, and it would touch the static resets in tools/test_batch_driver.gd, which T15 owns.

**Done looks like.** The digest walker lives in tests/support/resource_digest.gd, and palette_materials_pin_test passes with its PINS unchanged. tests/craft_materials_pin_test.gd was recorded before the refactor and passes unchanged after it, on both shape and pixels on the Mac Studio. make_weathered_pbr ends in enrich_standard_pbr. No hand-written `preset_material(...)` + `duplicate(false)` + `resource_name` sequence remains in enemy_boss_craft.gd, camp_craft_meshes.gd or craft_showcase_assembly.gd (git grep -n -P 'duplicate\(false\)' on those three files finds 0 hits). No `look_texture("rusted-salvaged-plate-worn"` remains in enemy_boss_craft.gd or arena_bowl_yard.gd, and craft_prop_meshes.gd keeps it only in weather_existing_material and salvage_wear_material. sketch:lint is green with no new L14 or L20 rows. The plain `npm run sketch:fast -- --base origin/entropy/gate` passes, apart from the known red slice1_patch_and_w1_craft_test, which is also red on main.

**Focused tests.**
- tests/craft_materials_pin_test.gd (new)
- tests/palette_materials_pin_test.gd
- tests/step5_enemy_boss_craft_test.gd
- tests/craft_lookdev_shader_test.gd
- tests/craft_pipeline_integration_test.gd
- tests/vista_atmosphere_test.gd
- tests/greybox_eradication_test.gd
- tests/mesh_census_test.gd
- tests/slice2_dig_waking_craft_test.gd
- tests/enemy_deflector_asset_test.gd
- tests/fub_enemy_materials_test.gd
- tests/dress_arb_test.gd
- tests/dress_arb_yard_test.gd
- tests/unit/mesh_fx_owners_case.gd (through its unit runner)
- tests/table_invariants_test.gd
- tests/slice1_patch_and_w1_craft_test.gd (known red on main; run it to show the same single failure)

**Risks.**
- Pixel digests are exact only on macOS arm64, and the test skips them elsewhere, as palette_materials_pin_test does. On Linux CI the shape hash alone cannot tell surface_grain's 128px normal texture from micro_normal_texture's 128px normal texture: both are unnamed ImageTextures. The proof run must be on the Mac Studio.
- craft_shader_material loses its ShaderMaterial.new() fallback for an unknown preset id. No caller can reach it, since all 26 src calls and 3 test calls pass a literal valid id, but a reviewer may ask. The PR should cite the grep, and craft_lookdev_shader_test already checks that the five presets load.
- The pin cases read FlashGuard.on through reduce_flashes. The test must not toggle the flash guard, and it relies on the warm-batch reset that already exists.
- The showcase getters are private statics, so the pin test calls CraftShowcaseAssembly._get_*_material() directly. About 140 test files already call private statics, and no lint forbids it.
- Recording about 80 pin cases is mechanical but long. The writer should record them from one failing run that prints 'got ...'; the palette test has no record mode.
- No file overlap with the seven in-flight units (G33, C15, S10, T15, V7, B11, E4) or with this round's other candidates: K3 (display.gd, grapple_rig.gd and the group constants; fx_library/vfx only for LEAD-172), D7 (design pages, registry.d), G34 (gate scripts) and T16 (park_schema_test, probe_dig_floor_drop_test, bmb_seams_case, warden_reactor.gd). V8 can land in any order. Only the plain sketch:fast base and the shared lint baseline file are common, and this slice changes neither.

**Not settled.**
- Not run: I did not run Godot, because reading settled the equality. Each fold is exact by its source, under the tile_m >= 0.4 and fresh-material conditions shown above. Part 2's pin run is the proof the writer must produce.
- Whether ArenaBowlYard.new() with an empty crowds array and no children runs _weather_yard_surfaces() headless without a tree. slice1_patch_and_w1_craft_test:258 does the same thing, but that test is red on main for another reason. If the case is awkward, drop the arena_bowl_yard part from the slice rather than weaken the pin.
- Whether the new tests/support file needs a committed .gd.uid, as the other support files have. The writer should commit whatever the import step generates.
- Whether the coordinator would rather keep the walker duplicated in the new test (about 55 lines) than move it into tests/support. The move is the smaller total and gives the walker two real callers.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- CampCraftMeshes.turntable_material() (camp_craft_meshes.gd:170) is a third caller of _sandstone_shader_mat ('customize_turntable', RUST.darkened(0.35), CHARCOAL.lerp(RUST,0.3), 1.4, 0.08). The part 2 pin list names only sandstone_material() and berm_material(), so the turntable material would go unpinned through the 3b change. Found with: git grep -n -P '_sandstone_shader_mat\(' TIP -> 3 calls (lines 171, 337, 347) plus the definition.
- CraftLookdev.make_unmasked_variant (craft_lookdev.gd:157-160 and 165) is an 11th hand copy of the 'preset_material, null check, duplicate(false), resource_name' job, inside craft_lookdev itself. git grep -n -P 'duplicate\(false\)' TIP -- sketches/core-loop/src finds 9 ShaderMaterial hits: camp 313, craft_lookdev 109 and 160, showcase 202/256/283/372/390, enemy_boss_craft 277. The scope lists every one of them except craft_lookdev:160. Folding it is optional (-3 lines), but if the brief takes it, pin make_unmasked_variant for each preset id.
- tests/contraptions_materials_test.gd:126-133 already pins weathered_material output on the contraption nodes (albedo_color, roughness, metallic, emission, shading_mode, cull_mode, uv1_triplanar, uv1_scale and texture size). That contradicts the scope's 'no test pins these materials today' and it is missing from focused_tests. It stays green under the fold (the values do not change), but it should be run. A plain sketch:fast may not pick it, because it names contraptions.gd and not craft_prop_meshes.gd.

**Claims in the scope that are wrong.**
- 'no test pins these materials today' is too strong. contraptions_materials_test hashes the weathered_material fields listed above on every contraption view, and greybox_eradication_test:149 checks weathered_material for texture and normal. Neither digests the pixels or every property, so the new pin test is still worth adding.
- Part 3b on craft_shader_material: dropping the `else ShaderMaterial.new()` fallback is not 'code the unit replaced'. It removes a branch that only looks dead, and writer rule 4 forbids that unless the brief names it. The id claim itself is correct: git grep -h -o -P '\bcraft_shader_material\([^,]+,\s*[^,]+' gives oil_slicked_iron 10, oxidized_hull_plating 12, plasma_conduit_core 7 (29 literal ids = 26 in src + 3 in tests, with no call(), string or Callable use). Keeping the fallback means duplicate_preset plus a null branch, which is no shorter than today's 3 lines. So the enemy_boss_craft half of 3b only saves lines if the brief explicitly authorises the drop.
- 'unsettled: whether the tests/support file needs a committed .gd.uid' is settled. Lint L18 (scripts/sketch-lint.mjs lintL18) fails any tracked .gd that has no tracked NAME.gd.uid, so the uid must be committed for both new files.
- Minor: the scope counts weathered_material callers in activities as 15. The per-line listing shows 17 call lines in activities.gd (997, 1083, 1087, 1155, 1160, 1275, 1279, 1283, 1293, 2510, 2517, 2522, 2540, 2571, 2575, ...). The count does not affect the plan. All 14 positional use_plate=true callers pass tile_m between 1.8 and 3.2, and the rest take the default 3.2, so maxf(0.4, tile_m) == tile_m holds.

**Overlap with the unit in flight.**
- None at the file level. Fetched origin; the pushed in-flight branches origin/entropy/c15-mind-deck-in-combat (37 files) and origin/entropy/s10-audio-lookups-in-tools (17 files) touch none of craft_lookdev.gd, craft_prop_meshes.gd, enemy_boss_craft.gd, camp_craft_meshes.gd, craft_showcase_assembly.gd, arena_bowl_yard.gd, palette_materials_pin_test.gd or the two new test files. G33, T15, V7, B11 and E4 are not pushed, and their owned-file lists do not name these files.
- Near misses only. S10 owns stake_devices.gd and highdraft_scenery.gd, which call weathered_material and enrich_standard_pbr; the slice changes neither caller. T15 owns tools/test_batch_driver.gd; the slice adds no static (the new tests/support file must have static funcs only, or lintPreloadedTestSupport runs L14 on it), so the driver is untouched.
- Round 47 candidates: K3 (display.gd, grapple_rig.gd, group constants, pilot_story word caps), D7 (design pages, registry.d), G34 (scripts/gate, scripts/lib/machine-lock.mjs) and T16 (park_schema_test, probe_dig_floor_drop_test, bmb_seams_case, warden_reactor.gd) share no file with V8. V8 can land in any order.

**The plan the check recommends.** Keep the scope's three folds, which are exact by reading. I checked each one: surface_grain never sets albedo_texture; weather_existing_material on a fresh shaded StandardMaterial3D runs surface_grain and then the plate with uv1_scale ONE/maxf(0.4,tile_m); every tile_m is between 1.8 and 5.5; melt_material comes from arena_bowl_dress._slot_material('slag_glow'), which never sets shading_mode; and enrich's three null guards are all true on a fresh material.

Make the test side smaller:
(1) Do not add a fourth copy of the RECORDED_ON platform block. LEAD-197 already counts three: sound_render_pin_test, palette_materials_pin_test and mesh_census_test. Put both the walker and the compare loop (the names-equal check, the platform skip, and the shape and pixel checks per case) in tests/support/resource_digest.gd as static funcs, for example digest(resource) and check(t, cases, pins, recorded_on). palette_materials_pin_test and the new craft_materials_pin_test then each keep only PINS and _cases(), and palette's PINS stay byte-identical.
(2) Pin one tuple per distinct value that reaches the changed lines, not all ~40 weathered tuples: the tile_m values 1.8, 2.0, 2.2, 2.4, 2.6, 2.8, 3.0 and the default 3.2, plus an emission>0 case, a roughness>=0.9-with-emission case (ward_lantern) and one dynamic-colour sample. Add every craft_shader_material call tuple only if the fallback drop is authorised (otherwise leave craft_shader_material out of 3b and out of the pins). Add the three _sandstone_shader_mat entry points including turntable_material, the five showcase getters, brindle_armour_material(SLATE), make_weathered_pbr's 4 tuples, and the ArenaBowlYard case. That is about 30 cases instead of about 80, with the same proof strength.
(3) Optional and free: fold make_unmasked_variant's hand duplicate into duplicate_preset(id, id + "_unmasked"), keeping its own null return, and pin it.

Commit order stays the same: support move, then pins recorded on unchanged code, then 3a, 3b and 3c each on their own.

**What the brief must carry.**
- Add CampCraftMeshes.turntable_material() to the pin cases (third _sandstone_shader_mat caller, camp_craft_meshes.gd:170).
- Decide explicitly on craft_shader_material's `else ShaderMaterial.new()` fallback (enemy_boss_craft.gd:277). Either authorise its removal in the brief, citing the grep (29 of 29 calls pass a literal valid preset id: oil_slicked_iron 10, oxidized_hull_plating 12, plasma_conduit_core 7), or tell the writer to leave craft_shader_material's lines 276-278 alone. Writer rule 4 otherwise forbids dropping it.
- The new tests/support/resource_digest.gd and tests/craft_materials_pin_test.gd must each commit their .gd.uid (lint L18). The support file holds no static var (the L14 check via lintPreloadedTestSupport).
- Do not add a fourth RECORDED_ON plus OS.get_name()/Engine.get_architecture_name() block (LEAD-197). Put the platform check and the pin-compare loop in resource_digest.gd beside the walker, so both pin tests call it.
- Add tests/contraptions_materials_test.gd to the focused tests. It already hashes weathered_material fields, and the plain sketch:fast may not select it.
- State that the pin digests must be recorded and re-run on the Mac Studio (macOS arm64). On Linux only the shape hash runs, and it cannot tell surface_grain's normal texture from micro_normal_texture's.
- Cite the cycle check: adding `const CraftPropMeshes := preload("res://src/presentation/craft_prop_meshes.gd")` to enemy_boss_craft.gd creates no L16 cycle. craft_prop_meshes reaches only 7 scripts (palette, palette_materials, material_slots, hero_kitbash_sculptor, craft_lookdev, flash_guard), not enemy_boss_craft. A scratch run of buildScriptGraph and lintL16 gave 112 findings before and after the edit, and it is presentation to presentation, so there is no L20 row.
- Optional: name make_unmasked_variant (craft_lookdev.gd:157-165) as an 11th duplicate_preset site the writer may fold, with a pin case per preset if taken.
- Keep the scope's 'leave' list: spillway_scenery, destructibles (new L20 pair), pilot_gear_kit (x2.4 float), the shared flash-guard cache boilerplate (T15 owns test_batch_driver), weathered_material's use_plate parameter (a delete candidate only; its callers include stake_devices.gd, which S10 owns).
