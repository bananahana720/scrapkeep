# Scope of unit C26, round 59

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C26: one owner for rule B6 (ancient_enamel never glows). LEAD-361.

**Why.** Rule B6 has two copies today. One is `Consumables.apply_vertex_color_materials` in src/build/consumables.gd (lines 539-574), which C24's case pins. The other is the private `_apply_vertex_color_materials` in src/presentation/w50_asset_hooks.gd (lines 97-122, with `VERTEX_COLOR_SLOTS` on line 45). No test pins the second copy. Its only caller is `instantiate_prop` (line 91). The fix deletes about 28 lines, adds one preload and one call, and adds no layer.

Layer check: LAYERS is core < movement < build < combat < boss < world < presentation < ui. A presentation file loading a build file is a downward load. I ran the real `buildScriptGraph`, `lintL16` and `lintL20` from scripts/sketch-lint.mjs on a scratch copy of 9971417d3 (646 src scripts), once as is and once with the preload added. L16 (cycles) gave 112 findings before and 112 after, with nothing new; w50_asset_hooks.gd is in no cycle, and neither file reaches the other today. L20 gave no new pair.

The two copies differ, but not for any asset the game loads through this path:
(a) Name list. w50 lists paint, hydraulic, pilot and ancient_enamel. Consumables lists paint, hydraulic and ancient_enamel, and also patches any surface that has vertex colours and no emission.
(b) Only w50 sets `albedo_color = WHITE`.
(c) w50 compares the raw resource name; Consumables lowercases it.
(d) w50 copies every surface of every mesh and turns a non-StandardMaterial3D or null material into a new StandardMaterial3D. Consumables copies only the surfaces it patches and only the meshes that hold one.
(e) w50 returns void; Consumables returns the number patched.

I read the glTF JSON of every glb that reaches `instantiate_prop` in the game. That is 17 files: 3 W50 consumables, 4 actives, 4 stations, 4 relic effects and sable_stake; mortar_shell appears twice and orbital_mesh() does not go through the rule. Every surface has COLOR_0 and a material. The only material names are hydraulic and paint (listed, with no baseColorFactor, so the albedo is already white) and field and cons_amber_rim (unlisted, with a non-zero emissiveFactor). Every mesh holds a hydraulic or paint surface, so both rules copy every mesh, and they give the same per-surface vertex colour, albedo and emission. None of these files uses `pilot` or `ancient_enamel`, and every name is lowercase. The only change is identity: the unlisted emissive materials stay shared with the import cache instead of being copied for each instance. InkOutline twins them through a surface override cached in meta (ink_outline.gd `_twin`), which looks the same.

The four test-only glbs in w50_3d_assets_test's NEW_GLBS also go through `instantiate_prop`: shell_patch, pilot_patch_anim, patch_husk_sticker and ally_husk_wreck. In them the non-emissive bare_metal, rubber, copper and class_accent surfaces would newly get the vertex colour flag. No game code instantiates these files through this path, and no assertion in that test reads the flag (it checks HAZARD albedo and emission, triangle counts, draws and geometry).

**Files it would change.**
- sketches/core-loop/src/presentation/w50_asset_hooks.gd
- sketches/core-loop/tests/unit/vertex_color_materials_case.gd

**Searches it ran.**
- git grep -n -P 'ancient_enamel|vertex_color_materials|_apply_vertex_color' 9971417d3 -- sketches/core-loop/*.gd scripts: B6 code appears only at consumables.gd:54,535-574,582 and w50_asset_hooks.gd:45,91,97,119, and the only test is tests/unit/vertex_color_materials_case.gd:8,13,17. The other ancient_enamel hits (hero_assets.gd, waking_dress.gd, arena_waking_dress.gd, swarm_remnant.gd, reactor_relic.gd, enemy_boss_craft.gd, bake_look.gd:3) build their own enamel materials or bake lists; none is a copy of the vertex-colour rule.
- git grep -c -P 'instantiate_prop\b' 9971417d3 -- sketches/core-loop scripts: w50_asset_hooks.gd 6 (the definition plus 5 internal callers: dress_consumable_drop, dress_station, dress_dropped_active, dress_sable_stake, _acquire) and tests/w50_3d_assets_test.gd 1 (line 102). No other caller.
- git grep -n -P 'apply_vertex_color_materials|instantiate_model\b|_instantiate_with_count' 9971417d3: Consumables callers are _instantiate_with_count (582), Cradle and balloon (611, 615, 624), tests/consumables_test.gd:67 and the unit case:13.
- git grep -n -P 'w50_asset_hooks|W50AssetHooks' 9971417d3 -- src tests tools scripts (excluding registry): presentation.gd:36,166; w50_3d_assets_test.gd; test_batch_driver.gd:72 (reset path); sketch-lint.test.mjs:1101 (reset_for_tests). No source scan pins VERTEX_COLOR_SLOTS or _apply_vertex_color_materials.
- git show 9971417d3:scripts/sketch-lint.baseline.json | grep -n -P 'w50_asset_hooks|build/consumables|vertex_color_materials_case': consumables.gd is only in L16 (line 262) and in L20 upward pairs (469-471, 562). w50_asset_hooks.gd has no entry, and neither file is under L26, so C25 does not touch these files.
- git grep -n -P 'patch_assets\(\)|PATCH_ASSETS|\.w50_assets\b' 9971417d3 -- src tests tools: PATCH_ASSETS and patch_assets() appear only at w50_asset_hooks.gd:39,72-73. Nothing calls them, so they are a delete candidate that this unit does not delete.
- git show 9971417d3:sketches/core-loop/project.godot | grep -i warning: no hits, so the GDScript warning defaults apply.
- Scratch node script that read glTF JSON (materials, COLOR_0, baseColorFactor, emissiveFactor, mesh grouping) from the 21 glbs above plus the other consumables glbs; results are in the why field.
- Scratch node script that ran lintL16 and lintL20 on src at 9971417d3 with and without the new preload: L16 found 112 both times, nothing new; L20 found nothing new.

**Parts.**
- **w50_asset_hooks.gd: route instantiate_prop through the owner.** Add `const Consumables := preload("res://src/build/consumables.gd")` beside the InkOutline preload (line 3). In `instantiate_prop`, replace `_apply_vertex_color_materials(inst)` (line 91) with `Consumables.apply_vertex_color_materials(inst)` and discard the count. Delete `static func _apply_vertex_color_materials` (lines 97-122) and `const VERTEX_COLOR_SLOTS` (line 45), which nothing else reads. Delete the quirk line above `instantiate_prop` (line 82), because the owner already carries the same quirk note at consumables.gd:535-538; a reviewer may prefer to keep it, and either is within the rules. No change to consumables.gd: keep VERTEX_COLOR_SURFACES as it is and do not add `pilot`. No game asset on either path has a pilot surface, and pilot surfaces carry colours without emission, so the colour branch already covers them.
- **vertex_color_materials_case.gd: prove the w50 route.** Preload `res://src/presentation/w50_asset_hooks.gd` and add one block: call `W50AssetHooks.instantiate_prop(Consumables.model_path_of(Consumables.FOREMAN_MEMO), "Memo", false)`, the only glb with an ancient_enamel surface (cons_foreman_memo.glb). Find its ancient_enamel surface and check three things: it is not the material of a raw `ModelFile.kept(path).instantiate()` (the imported scenes share resources, so equality means the rule did not run), it has `vertex_color_use_as_albedo` set, and `emission_enabled` is off. Free both instances. This check fails if `instantiate_prop` stops calling the owner. The existing checks with a glowing input keep pinning the rule itself, which now has one home. tests/unit/model_file_case.gd sets the precedent for unit cases that load glbs.
- **One-off proof that nothing visible changes (not committed).** Before and after the change, run a scratch probe from artifacts/local (by absolute --script path, with HOME set to a scratch folder). It calls `instantiate_prop` on each of the 17 game-path glbs and dumps, per surface: resource_name, vertex_color_use_as_albedo, albedo_color, emission_enabled, emission and emission_energy_multiplier. Diff the two dumps; they must be identical. Put the diff in the pull request text. This settles the one point I could only read, not run: that Godot 4.7.2 imports a non-zero glTF emissiveFactor as emission_enabled = true.

**Left, with reasons.**
- src/presentation/bake_look.gd VERTEX_BAKED (paint, pilot, ancient_enamel, hydraulic) is a related list for a different rule (which surfaces get the AO bake), not a copy of B6. Merging it would widen this unit.
- hero_assets.gd ancient_enamel handling (lines 257, 293-299, 2316, 2595, 2620) builds its own enamel material and a ':lit' damage-flash twin that hero_warden_assets_test pins. It is a separate material table, not the vertex-colour rule. The flash may sit uneasily with 'never emissive' in VISUAL-LANGUAGE.md:406, but that is a design question, not structure.
- Moving the rule out of src/build into presentation. That would add a new upward build-to-presentation pair, which L20 refuses ('never list the pair'), or would push the rule into palette_materials.gd only because that pair is already baselined. Neither is worth it.
- PATCH_ASSETS and patch_assets() in w50_asset_hooks.gd have no caller. List them as a delete candidate in the report; under writer rule 4 they are not this unit's to delete.
- tests/consumables_test.gd stays as it is. T31 owns the comment strip of top-level c* tests, and this unit only runs that test.
- tests/w50_3d_assets_test.gd stays as it is. The route proof belongs in the one B6 case.

**Done looks like.** w50_asset_hooks.gd has no `_apply_vertex_color_materials`, no `VERTEX_COLOR_SLOTS` and no `ancient_enamel` string, and `instantiate_prop` calls `Consumables.apply_vertex_color_materials`. `git grep -n -P 'ancient_enamel' -- sketches/core-loop/src/presentation/w50_asset_hooks.gd` prints nothing, and `git grep -n -P 'emission_enabled = false' -- sketches/core-loop/src` shows the B6 line only in consumables.gd. tests/unit/vertex_color_materials_case.gd has a check that fails when `instantiate_prop` skips the owner, shown by planting a scratch copy without the call. The before-and-after per-surface dump of the 17 game-path glbs is identical. `npm run sketch:lint` adds no baseline key (L16 and L20 unchanged), and the focused tests and `npm run sketch:fast -- --base <gate tip>` pass.

**Focused tests.**
- sketches/core-loop/tests/unit_suite_test.gd (runs tests/unit/vertex_color_materials_case.gd)
- sketches/core-loop/tests/w50_3d_assets_test.gd
- sketches/core-loop/tests/consumables_test.gd
- npm run sketch:lint
- node scripts/sketch-lint.test.mjs (reset_for_tests pin at line 1101 is unaffected but cheap to confirm)

**Risks.**
- Hard limit 1 says no change to mesh output. Per-surface properties stay identical for every game asset, but material identity changes. The unlisted emissive materials (field, cons_amber_rim) on w50 props become shared with the import cache instead of copied for each instance, the same as the Cradle cartridge path already does for the same three W50 consumable glbs. InkOutline's twin and hull caches then sit on shared resources, which means fewer resources and the same look. Anything that later changes a w50 prop's surface material in place would now change it for every instance. I found no such write in w50_asset_hooks.gd or Cradle.hold_cartridge/step, but I did not scan every global pass over the tree (graphics presets, bake_warm).
- The no-visible-change argument depends on Godot importing glTF emissiveFactor > 0 as emission_enabled = true. If it did not, the consumables rule would newly set the vertex colour flag on the field and cons_amber_rim surfaces of w50 props. The before-and-after dump settles this; I did not run Godot.
- Test-only glbs (shell_patch, pilot_patch_anim, patch_husk_sticker, ally_husk_wreck) newly get the vertex colour flag on bare_metal, rubber, copper and class_accent when instantiated through `instantiate_prop` in w50_3d_assets_test. No assertion reads that flag, and no game code takes that path.
- The new unit-case block loads a real glb, which makes the case slightly slower and adds an import dependency. The 360 s smoke budget and model_file_case's precedent suggest this is fine.
- Discarding the int return of a static call: project.godot sets no GDScript warnings, so the default applies (return-value-discarded is off by default in Godot 4). If the writer sees the warning, binding the result is not an option without a no-op variable, so they should report it rather than work around it.

**Not settled.**
- I did not confirm with Godot that the imported field and cons_amber_rim materials have emission_enabled = true, or whether the 4.7.2 importer already sets vertex_color_use_as_albedo from COLOR_0. The writer's before-and-after dump settles both.
- I did not open C27's lead rows. If C27's 'effects pool' covers w50_asset_hooks.gd's `_pools`, `_acquire` or `_release_from`, the two units share that file, and C26 should land first because it is small and touches only lines 3, 45, 82, 91 and 97-122. I found no file overlap with T29, T25, T31 (C26 does not edit consumables_test.gd), T32, C25 (no L26 key on these files), D14 (no design page names `_apply_vertex_color_materials` or `VERTEX_COLOR_SLOTS`), G51 or T33.
- Whether reviewers want the quirk line above `instantiate_prop` (w50_asset_hooks.gd:82) kept. The plan deletes it as a copy of the owner's note.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Done check: "`git grep -n -P 'emission_enabled = false' -- sketches/core-loop/src` shows the B6 line only in consumables.gd" is wrong. At 9971417d3 that grep prints 7 hits in 7 files: mind_dress.gd:252, consumables.gd:569, enemy.gd:787, vault.gd:38, destructible_kit.gd:64, hero_assets.gd:2721 and w50_asset_hooks.gd:120. After the change, 6 remain. Reword it as: no hit in w50_asset_hooks.gd, and the only ancient_enamel-tied hit is consumables.gd:569.
- Count of game-path glbs: there are 15 distinct files, not 17. `dress_station` is reached only with scrapper, part_press and tri_terminal (`_maybe_dress`), so prop_scrap_ingot.glb is reached only through w50_3d_assets_test's NEW_GLBS. RELIC_VFX_MODELS.mortar_shell is the same file as ACTIVE_WORLD_MODELS.slag_mortar. The conclusion stands: I re-read all 29 glbs' glTF JSON. Every primitive has COLOR_0 (0 without, once a falsy accessor index 0 is handled). Every mesh holds a surface that both rules patch. Listed materials have no baseColorFactor, or [1,1,1,1] for pilot. The only unlisted materials on game-path files (field, cons_amber_rim) have a non-zero emissiveFactor.
- Minor: the scope says 5 internal callers of instantiate_prop. That is right (lines 253, 269, 310, 327 and 472 in `_acquire`), but `_acquire` refills pools that `_clear_live_props` frees on stage_entered, stage_content_cleared, player_died and run_ended. So instantiate_prop runs again during play on every stage, not once. That matters for the cost risk below.

**Overlap with the unit in flight.**
- None at file level. C27's 'effects pool and spawner' is LEAD-59 (tools/fx_capture.gd into vfx.gd and kill_mark.gd, FxLibrary.Pools) and LEAD-32 (spawner privates), not w50_asset_hooks.gd's `_pools`.
- C25 (L26) has no baseline key on w50_asset_hooks.gd or consumables.gd. In the baseline, consumables.gd appears only under L16 (line 262) and L20 (lines 469-471, 562).
- T31 owns tests/consumables_test.gd (top-level c*). C26 only runs it. tests/unit/vertex_color_materials_case.gd is not top-level, so no T-strip unit owns it.
- T29, T25, T32, D14 and G51: no shared files. No .md, .json or .tsv page names `_apply_vertex_color_materials`, `VERTEX_COLOR_SLOTS` or `apply_vertex_color_materials` outside the sweep's own records.
- T33 (LEAD-356, labels containing '] ') is not a file overlap, but the new check labels in the unit case must not contain ']'.

**The plan the check recommends.** Keep the scout's plan. It is the smallest: one preload, one call, and it deletes `VERTEX_COLOR_SLOTS`, `_apply_vertex_color_materials` and the copied quirk line. I applied exactly that edit to a scratch copy of 9971417d3 and ran the real `node scripts/sketch-lint.mjs --sketch core-loop` (in a scratch git repo) before and after. Both runs report 0 findings with the same baseline counts (L16=112, L20=249, L26=33, L27=9), so there is no new cycle and no new pair.

One change in the owner is worth taking in the same unit. `Consumables.apply_vertex_color_materials` calls `mesh.surface_get_arrays(s)` on every StandardMaterial3D surface before it checks the name. That call goes through `RenderingServer.mesh_surface_get_arrays`, which on the real renderer reads the vertex buffer back from the GPU. The w50 copy never did this. After the merge, every w50 prop instance (stations, stakes, drop cartridges, and relic and active pools refilled each stage during combat) pays 2 readbacks. Replace the two-line `has_colors` with `(mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) != 0`, the pattern bake_look.gd:80/250 already uses. It gives the same answer for every glb (all COLOR_0 surfaces carry the colour format), works under the dummy renderer, needs no readback, and leaves one line less. If the Gate prefers not to touch consumables.gd, the writer must instead show frame cost is unchanged. I could not measure the readback cost on 4.7.2.

Leave PATCH_ASSETS and patch_assets() as delete candidates (writer rule 4), and leave bake_look VERTEX_BAKED and the hero_assets enamel table alone, as the scout said.

**What the brief must carry.**
- Work order 3: add the route check to tests/unit/vertex_color_materials_case.gd first, see it pass on the base 9971417d3 (the old w50 copy duplicates every material, so the identity check passes), then make the change. Separately, show that it fails on a scratch copy of w50_asset_hooks.gd whose instantiate_prop calls nothing.
- In that check, the material-identity comparison against a raw `ModelFile.kept(path).instantiate()` is the only part that fails when the route is dropped. cons_foreman_memo.glb's only material is ancient_enamel, with COLOR_0 and no emissiveFactor. Its raw import is therefore already non-emissive, and may already have the vertex colour flag, so the two flag checks alone prove nothing. Keep the identity check, and free both instances.
- New check labels must not contain ']' (LEAD-356 / T33: failedChecks in scripts/known-failing.mjs cuts labels at '] ').
- The before-and-after Godot dump should cover all 21 NEW_GLBS in w50_3d_assets_test, not only the game path. The 15 game-path files must match exactly (vertex_color_use_as_albedo, albedo_color, emission_enabled, emission, emission_energy_multiplier per surface). The expected test-only differences are the vertex colour flag on non-emissive unlisted surfaces of pilot_patch_anim.glb and shell_patch.glb (bare_metal, rubber, copper, class_accent). List them in the PR. pilot surfaces have baseColorFactor [1,1,1,1], so albedo does not change. w50_3d_assets_test's HAZARD albedo and emission checks are unaffected: no material on these files has a HAZARD base or emissive colour, and unlisted albedos were already kept by the old copy.
- Owner edit (recommended): in consumables.gd, replace the `surface_get_arrays` and `has_colors` lines with `(mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) != 0`, so the merge adds no GPU readback per w50 prop. Pools are freed and rebuilt each stage by `_clear_live_props`. Add consumables.gd to files_owned. C24's case still passes because its meshes have no colour format. If this edit is not taken, the PR must say why the extra readbacks cost nothing.
- Reword the done grep: `git grep -n -P 'ancient_enamel|VERTEX_COLOR_SLOTS|_apply_vertex_color|emission_enabled = false' -- sketches/core-loop/src/presentation/w50_asset_hooks.gd` prints nothing. Do not claim that consumables.gd holds the only `emission_enabled = false` in src (6 files keep one).
- Name the full-lint evidence. On a scratch copy of 9971417d3 with the planned edit applied, `node scripts/sketch-lint.mjs --sketch core-loop` reported 0 findings, with the baseline counts unchanged before and after (L16=112, L20=249, L26=33, L27=9). The writer reruns `npm run sketch:lint` in the real checkout.
- Focused tests: tests/unit_suite_test.gd, tests/w50_3d_assets_test.gd, tests/consumables_test.gd and tests/mesh_census_test.gd (it reads these glbs raw, so it should be unaffected; it is cheap confirmation), plus one plain `npm run sketch:fast -- --base origin/entropy/gate`.
