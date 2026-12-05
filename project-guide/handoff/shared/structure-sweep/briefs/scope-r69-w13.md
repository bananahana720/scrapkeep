# Scope of unit W13, round 69

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** W13: The park slot helpers live below world, so the park recipes stop loading recipe props (LEAD-419, prerequisite 1 of WORLD-11)

**Why.** At tip b483ae7ed, park_recipes.gd, rescue_site.gd and sluice_valves.gd load src/presentation/recipe_props.gd only for META_FADE, is_slot_role and slot_material. Those three are a meta-key string and two lookups into the slot table in src/presentation/material_slots.gd, which is a pure data file that loads nothing. Moving the table down into world, putting the two lookups beside it and putting the key in core/model_file.gd removes 5 L20 entries. I proved this on a scratch copy of the tip (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/w13/head). The lint reported exactly 5 entries as "no longer offends" and no other finding. After --write-baseline, L20 went from 247 to 242 and L16 stayed at 112 with no change, and the lint passed. The entries that drop are park_recipes -> recipe_props (the pair the lead names), park_recipes -> material_slots, park_terrain -> material_slots, rescue_site -> recipe_props and sluice_valves -> recipe_props. This also unblocks half of WORLD-11. "Below world" cannot mean core: tests/unit/core_upward_loads_case.gd fails any core file that quotes a res://src/presentation/ path not ending in .gd, and the SLOTS table quotes res://src/presentation/sandstone.gdshader twice and res://src/presentation/clutter.gdshader once. So the table goes to world, the lowest layer that uses it, which is also TADR-014's rule ("moves to the lowest layer that uses it"). The key goes to core/model_file.gd, which already exists and is a class_name, so no caller needs a new preload. No logic changes. The only text change is the push_error prefix "recipe_props:" becoming "material_slots:", a developer log that no test or player sees.

**Files it would change.**
- sketches/core-loop/src/presentation/material_slots.gd (git mv to sketches/core-loop/src/world/material_slots.gd)
- sketches/core-loop/src/presentation/material_slots.gd.uid (git mv to sketches/core-loop/src/world/material_slots.gd.uid)
- sketches/core-loop/src/world/material_slots.gd
- sketches/core-loop/src/world/material_slots.gd.uid
- sketches/core-loop/src/presentation/recipe_props.gd
- sketches/core-loop/src/core/model_file.gd
- sketches/core-loop/src/world/park/park_recipes.gd
- sketches/core-loop/src/world/park/park_terrain.gd
- sketches/core-loop/src/world/rescue_site.gd
- sketches/core-loop/src/world/sluice_valves.gd
- sketches/core-loop/src/world/contraptions.gd
- sketches/core-loop/src/presentation/graphics_preset.gd
- sketches/core-loop/src/presentation/beacon_look.gd
- sketches/core-loop/src/presentation/dig_scenery.gd
- sketches/core-loop/src/presentation/palette_materials.gd
- sketches/core-loop/src/presentation/title_intro_player.gd
- sketches/core-loop/tools/asset_capture.gd
- sketches/core-loop/tools/blender/park/landmarks.py
- sketches/core-loop/tests/recipe_props_test.gd
- sketches/core-loop/tests/material_slots_test.gd
- sketches/core-loop/tests/cog_ui_test.gd
- sketches/core-loop/tests/dig_scenery_test.gd
- sketches/core-loop/tests/dress_arb_test.gd
- sketches/core-loop/tests/spillway_scenery_test.gd
- sketches/core-loop/tests/asset_capture_test.gd
- sketches/core-loop/tests/palette_materials_pin_test.gd
- sketches/core-loop/tests/park_ground_bite_test.gd
- sketches/core-loop/tests/park_ground_surface_test.gd
- sketches/core-loop/tests/park_ground_texture_test.gd
- sketches/core-loop/tests/table_invariants_test.gd
- sketches/core-loop/design-v3/park/LANDMARK-CARDS.md
- docs/promises/W1-136.md
- scripts/sketch-lint.baseline.json (only through the writer's --write-baseline run after C34 lands; C34 owns it now)

**Searches it ran.**
- git grep -n -P 'META_FADE|is_slot_role|slot_material' TIP -- . -> 3 definitions, all in src/presentation/recipe_props.gd (lines 5, 20, 27). Callers of the three: park_recipes.gd (META_FADE 4: lines 655, 767, 851, 1427; is_slot_role/slot_material 2+2: lines 849-850, 1685-1686), rescue_site.gd:287-288, sluice_valves.gd:295, 305, contraptions.gd (slot_material :675, META_FADE :680), graphics_preset.gd:210 (META_FADE), beacon_look.gd:107 (slot_material), recipe_props.gd itself (META_FADE :56; slot_material :62, :88), tools/asset_capture.gd:317-318, and tests cog_ui:142, dig_scenery:126, dress_arb:234-235, spillway_scenery:522, recipe_props_test:32-33, 53, 83, 107. Same name but a different function, not moved: PaletteMaterials.slot_material, pilot_gear_kit.slot_material, and a private _slot_material in arena_bowl_dress, arena_mind_dress, dig_scenery, model_kit, grapple_rig and craft_sculptor_capture.
- For every file that preloads res://src/presentation/recipe_props.gd, I counted the RecipeProps members it uses: 21 files. Five use only the three helpers: park_recipes, rescue_site, sluice_valves, graphics_preset and tools/asset_capture. They lose the preload; beacon_look and contraptions keep it for shells/base. fabricators, bay, camp_hub, stake_devices, arena_bowl_dress, dig_scenery and spillway_scenery use base/shells/hull helpers and stay as they are.
- git grep -n -P 'presentation/material_slots' TIP -> 7 src preloads (beacon_look:6, dig_scenery:5, palette_materials:139, recipe_props:3, title_intro_player:9, park_recipes:1773 inside the Placer class, park_terrain:8), 7 test preloads (asset_capture, material_slots, palette_materials_pin, park_ground_bite, park_ground_surface, park_ground_texture, table_invariants), tools/asset_capture.gd:356 (_hashes path list), tools/blender/park/landmarks.py:23 (docstring), design-v3/park/LANDMARK-CARDS.md:34 (cites src/presentation/material_slots.gd:19-51, already stale: SLOTS is lines 3-36 of a 50-line file), docs/promises/W1-136.md:14, and frozen sweep records core.md and world.md (not edited)
- git show TIP:scripts/sketch-lint.baseline.json -> L20 holds 247 entries; 21 of them name a touched file. Pairs that drop: park_recipes->material_slots (line 655), park_recipes->recipe_props (line 656), park_terrain->material_slots (line 657), rescue_site->recipe_props (line 663), sluice_valves->recipe_props (line 666). L16 holds 112 entries, including graphics_preset, contraptions and rescue_site; recipe_props, material_slots and model_file are in no loop. L14 has recipe_props.gd:_pieces (unchanged).
- Scratch copy: git archive of TIP's scripts, sketches/core-loop minus assets, package.json and adr into /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/w13/base, then node scripts/sketch-lint.mjs --sketch core-loop -> pass, L20=247, L16=112. The same copy with the planned edits applied by perl (w13/head) -> fail with exactly the 5 BASELINE 'no longer offends: remove from baseline' L20 findings above and nothing else. After --write-baseline: the diff is 5 deletions, the lint passes, L20=242, L16=112, and L23=1, L27=9 and L14=127 are unchanged.
- git show TIP:sketches/core-loop/tests/unit/core_upward_loads_case.gd -> UNSEEN_PATTERN fails any src/core file that quotes res://src/(presentation|...)/ not ending in .gd. material_slots.gd SLOTS quotes res://src/presentation/sandstone.gdshader (x2) and res://src/presentation/clutter.gdshader, so core is ruled out and world is the lowest layer that fits
- git show TIP:sketches/core-loop/tests/unit/model_loads_case.gd -> load(...) as Material is not counted as a model read. graphics_preset.gd has 0 load() calls, so naming ModelFile there adds no count. park_recipes stays at LEFT=4.
- git grep -n -P 'recipe_fade|not a material slot role' TIP -> the literal 'recipe_fade' appears in src only at recipe_props.gd:5, plus tests/graphics_preset_test.gd:30, which sets it by literal and so pins the value. The error text appears only at its source; no test pins it.
- git grep for bool-first _check in the 12 tests this unit edits -> only tests/asset_capture_test.gd:21 has 'func _check(ok: bool, label: String)', which T57 may pick
- git grep -n -P '\b(clear_zones|in_clear|spans_park|_zone|ROUTE_LANE_HALF_M|LANDMARK|DROP_IN)\b' TIP -- park_recipes.gd -> constants at 133, 143-144 and the block at 987-1061, which uses GREYBOX (line 22, also copied at park_schema.gd:86). Outside callers: park_props.gd:235, 1077; perch_points.gd (6); bowl_approach.gd:151; tools/matchup_lab.gd:1399; tools/park_props_plan.gd:204; tests/support/park_ground.gd:37; 11 tests; 2 design-v3 pages
- Preloads of each park file: park_stamps.gd and regions.gd load nothing. park_schema.gd loads combat/rogue, director and others and sits in an L16 loop with park_map, which loads park_recipes. park_map loads park_recipes.

**Parts.**
- **Move the slot table down to world.** git mv sketches/core-loop/src/presentation/material_slots.gd and its .uid to sketches/core-loop/src/world/material_slots.gd(.uid). Append static func slot_material(slot_name: String) -> Material and static func is_slot_role(slot_name: String) -> bool, moved verbatim from recipe_props.gd lines 20-28 with MaterialSlots.row(...) written as row(...), and change the push_error prefix from 'recipe_props:' to 'material_slots:'. Repoint every preload of res://src/presentation/material_slots.gd to res://src/world/material_slots.gd: beacon_look:6, dig_scenery:5, palette_materials:139, recipe_props:3, title_intro_player:9, park_recipes:1773 (the Placer's Slots const), park_terrain:8, and the 7 test preloads. Also change tools/asset_capture.gd:356 _hashes entry 'src/presentation/material_slots.gd' to 'src/world/material_slots.gd', the landmarks.py:23 docstring path, LANDMARK-CARDS.md:34 (path, and line range corrected to the SLOTS lines) and W1-136.md:14.
- **Move the fade key to ModelFile.** In sketches/core-loop/src/core/model_file.gd add const META_FADE := "recipe_fade" after NO_FINISH, and delete it from recipe_props.gd:5. Every RecipeProps.META_FADE becomes ModelFile.META_FADE: recipe_props.shells, park_recipes (655, 767, 851, 1427), contraptions:680, graphics_preset:210, and tests cog_ui, dig_scenery, dress_arb (2), spillway_scenery and recipe_props_test (3). ModelFile is a class_name, so no preload is added.
- **Repoint the slot callers and drop dead preloads.** Delete slot_material and is_slot_role from recipe_props.gd; its own calls (steel_views, _place) become MaterialSlots.slot_material. In park_recipes.gd, rescue_site.gd, sluice_valves.gd and tools/asset_capture.gd, replace const RecipeProps := preload(recipe_props.gd) with const MaterialSlots := preload("res://src/world/material_slots.gd") and call MaterialSlots.is_slot_role/slot_material. In graphics_preset.gd delete the RecipeProps preload (line 4; its only use was META_FADE). In contraptions.gd add the MaterialSlots preload next to RecipeProps (it keeps RecipeProps for base/shells) and call MaterialSlots.slot_material at :675. beacon_look.gd:107 becomes MaterialSlots.slot_material (it already preloads MaterialSlots). Move the two checks at recipe_props_test.gd:32-33 into material_slots_test.gd as Slots.is_slot_role / Slots.slot_material, with the labels unchanged.
- **Baseline.** After C34 lands, run npm run sketch:lint -- --write-baseline. That deletes exactly the 5 L20 entries named in why, with no other change; L16 stays at 112. Do not edit the file by hand.
- **Prove nothing moved.** (1) git diff -M --color-moved=plain BASE HEAD shows material_slots.gd as a rename that only adds the two functions, and recipe_props.gd losing them as moved lines. (2) git grep -c '"recipe_fade"' -- sketches/core-loop/src gives 1 at base and 1 at head, and graphics_preset_test.gd:30, which sets that literal, passes unchanged. (3) git grep -n -P 'RecipeProps\.(META_FADE|is_slot_role|slot_material)|presentation/material_slots' -- sketches/core-loop docs gives 0 outside the frozen sweep records. (4) The lint output is as above. (5) The focused tests pass with no assertion or label changed, and the moved checks keep their labels. Slot materials stay identical because slot_material is still load() of the same row path, so Godot returns the same cached Resource that palette_materials_pin_test digests. A scene-hash probe is not needed because no logic changed.
- **Decision for the Gate: where the park's keep-clear zones live (WORLD-11 prerequisite 2, no code in W13).** The keep-clear zones are in sketches/core-loop/src/world/park/park_recipes.gd: ROUTE_LANE_HALF_M (133), DROP_IN and LANDMARK (143-144), and clear_zones, spans_park, _zone, _v2 and in_clear (987-1061). spans_park needs GREYBOX (line 22, also duplicated in park_schema.gd:86). Besides the anchor block (anchor_posts) and the Placer (_zones at 1814), they are read by presentation/park_props.gd, world/perch_points.gd, world/bowl_approach.gd, tools/matchup_lab.gd, tools/park_props_plan.gd, tests/support/park_ground.gd and 11 tests. That is why they cannot simply follow the anchors. Options: (a) leave them in park_recipes and hand in_clear to a moved anchor file as a callable: rejected, a one-caller knob. (b) Move them into park_schema.gd, which owns the park dict's shape: rejected, because park_schema is in an L16 loop that reaches park_map -> park_recipes, so park_recipes loading it would join that loop. (c) A new leaf src/world/park/clear_zones.gd: clean, but adds a file and still needs GREYBOX from somewhere. (d) Move them into src/world/park/park_stamps.gd, an existing 122-line leaf that loads nothing and is already loaded by park_recipes and park_terrain. Its frame/inside/bounds are the same oriented row-footprint geometry that _zone and in_clear compute; GREYBOX, the stamped-greybox-row prefix, comes with spans_park, and park_recipes reads Stamps.GREYBOX. Recommend (d): an existing file, no loop, no knob, and it puts the duplicated footprint math in one place. Record it as a call Andrew can overturn; the later WORLD-11 unit does the move.

**Left, with reasons.**
- Renaming MaterialSlots.slot_material to avoid the same-name PaletteMaterials.slot_material (all kinds, cached, sets resource_name): the clash exists today with RecipeProps.slot_material, and a rename would add churn outside the lead
- Folding the Placer's inner const Slots in park_recipes.gd:1773 into the new top-level MaterialSlots: it only needs its path changed, so the edit stays minimal
- Moving the park anchor block (WORLD-11) itself: it still waits on the keep-clear decision
- The other upward recipe_props pairs (fabricators, bay, camp_hub, contraptions, stake_devices): they use base/shells/hull helpers, not the three, and stake_devices.gd is C34's
- Deduplicating GREYBOX between park_recipes.gd and park_schema.gd: it belongs with the keep-clear move, not here
- Editing the frozen records project-guide/handoff/shared/structure-sweep/core.md and world.md, which name the old path: they are listed in scripts/ci/dated-records.json

**Done looks like.** sketches/core-loop/src/world/material_slots.gd exists, keeps its old uid, and holds SLOTS, row, ancient_roles, slot_material and is_slot_role. Nothing exists under src/presentation/material_slots.gd. recipe_props.gd has no META_FADE, slot_material or is_slot_role. core/model_file.gd holds META_FADE := "recipe_fade". park_recipes.gd, rescue_site.gd, sluice_valves.gd, graphics_preset.gd and tools/asset_capture.gd no longer preload recipe_props.gd. git grep finds no RecipeProps.(META_FADE|is_slot_role|slot_material) and no presentation/material_slots outside frozen records. After C34 lands, --write-baseline removes exactly the 5 L20 entries named above (247 to 242), with L16 unchanged at 112 and no other baseline change. The focused tests and npm run sketch:fast -- --base <stage> pass with no test weakened and no label changed.

**Focused tests.**
- sketches/core-loop/tests/recipe_props_test.gd
- sketches/core-loop/tests/material_slots_test.gd
- sketches/core-loop/tests/palette_materials_pin_test.gd
- sketches/core-loop/tests/graphics_preset_test.gd
- sketches/core-loop/tests/cog_ui_test.gd
- sketches/core-loop/tests/dig_scenery_test.gd
- sketches/core-loop/tests/dress_arb_test.gd
- sketches/core-loop/tests/spillway_scenery_test.gd
- sketches/core-loop/tests/asset_capture_test.gd
- sketches/core-loop/tests/park_ground_bite_test.gd
- sketches/core-loop/tests/park_ground_surface_test.gd
- sketches/core-loop/tests/park_ground_texture_test.gd
- sketches/core-loop/tests/table_invariants_test.gd
- sketches/core-loop/tests/park_anchors_test.gd
- sketches/core-loop/tests/park_footings_test.gd
- sketches/core-loop/tests/park_flume_piers_test.gd
- sketches/core-loop/tests/highdraft_scenery_test.gd
- sketches/core-loop/tests/contraptions_materials_test.gd
- sketches/core-loop/tests/park_recipes_contraptions_test.gd
- sketches/core-loop/tests/grapple_sluice_valve_test.gd
- sketches/core-loop/tests/park_rescue_test.gd
- sketches/core-loop/tests/rescue_cage_asset_test.gd
- sketches/core-loop/tests/unit_suite_test.gd (runs tests/unit/core_upward_loads_case, model_loads_case, world_constants_case, mesh_primitive_owners_case)

**Risks.**
- Held: scripts/sketch-lint.baseline.json belongs to C34 (round 68, in flight). The lint fails until the 5 stale L20 entries are removed, so W13 cannot pass sketch:lint or the pre-push hook before C34 lands and the writer reruns --write-baseline on top of it.
- Possible overlap with round-69 C35 (static material caches cleared between test files): W13 edits palette_materials.gd (line 139 preload path; it owns static _slot_materials), recipe_props.gd (L14 static _pieces) and core/model_file.gd (static _held/_warned with reset_for_tests). If C35's file list names any of these, land C35 first and rebase W13, or keep those files out of C35. Each W13 edit to them is one to three lines.
- Possible overlap with round-69 T57: tests/asset_capture_test.gd has a bool-first _check (line 21), and W13 must change its preload line 5. If T57 picks it, keep it out of T57's 28 or land W13 first.
- No overlap with G68, G69, T55, T56, F6, G70, G71 or D22 at the file level. D22 reads Python names in cited docs; landmarks.py is not a cited doc, and none of the CITING pages names recipe_props or material_slots. W13 runs, but does not edit, test_batch_reset_test (T55) and arena_stands_camp_test (T56).
- contraptions.gd:675 and recipe_props._place call slot_material without an is_slot_role guard, so every surface that is not a slot already push_errors. Only the log prefix changes; no test pins it (git grep found 0 hits).
- The tools/asset_capture.gd _hashes key changes from src/presentation/material_slots.gd to src/world/material_slots.gd, so a capture manifest kept locally from before the change will look stale once. No checked-in file stores that key.
- The lead says 'below world', but core is ruled out by tests/unit/core_upward_loads_case.gd (the table quotes presentation .gdshader paths). World is the lowest layer that fits; the anchor block can still load it without an L20 pair or a loop, because material_slots.gd loads nothing.

**Not settled.**
- I did not run Godot. Whether every touched script parses, and whether the focused tests pass, is settled only by reading: the moved code is verbatim, ModelFile is a global class_name, and the Placer keeps its own const.
- Whether C35's file list includes palette_materials.gd, recipe_props.gd or model_file.gd. I could not see C35's scope.
- Whether T57's next 28 tests include asset_capture_test.gd.
- Whether ModelFile or MaterialSlots is the better home for META_FADE. I chose ModelFile because it is the core helper for placed model views (it already has slot() and NO_FINISH) and needs no new preloads in 5 tests and graphics_preset. MaterialSlots would also pass lint but would put a fade flag in a slot table.
- The keep-clear recommendation (park_stamps.gd) is a design call for the Gate to record; I did not measure that move line by line.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- The keep-clear recommendation (d), moving the zones into src/world/park/park_stamps.gd, is wrong as stated. tools/park_bake.gd:7 has TOOL_FILES := ["res://tools/park_bake.gd", "res://src/world/park/park_stamps.gd"], and tool_sha256() goes into each committed bake.json. git grep -l tool_sha256 -- sketches/core-loop/assets lists 7 bake.json files (park_crown, park_dam, park_flume, park_islands, park_pit, park_sinkhole and park_test), plus their graph.json files. bake.freshness() is pinned by park_bake_fresh_test.gd:29 ('committed bake is fresh'), park_graph_test.gd:31 and park_park_crown_test.gd:74. Any edit to park_stamps.gd therefore makes every committed park bake stale and forces a rebake of all seven parks. The scout's 'no knob, no loop' reasoning missed that cost.
- The overlaps with round-69 T57 and C35 are real, not just possible (see overlap_with_inflight). The scout listed both as unsettled.
- Small inaccuracy: LANDMARK-CARDS.md:34 does cite src/presentation/material_slots.gd:19-51, and SLOTS is lines 3-36, but re-citing a line range after the move recreates the same staleness. The page should name SLOTS in src/world/material_slots.gd without line numbers.

**Overlap with the unit in flight.**
- C34 (round 68, in flight) owns scripts/sketch-lint.baseline.json. I reproduced the lint on a scratch copy (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/w13v/head, made a scratch git repo because lintTrackedUids needs git ls-files). It fails with exactly 5 'no longer offends' L20 entries (park_recipes->material_slots, park_recipes->recipe_props, park_terrain->material_slots, rescue_site->recipe_props, sluice_valves->recipe_props) and nothing else. The totals stay at L16=112, L20=247 and L14=127. W13 cannot pass sketch:lint or the pre-push hook (scripts/hooks/pre-push.mjs imports sketch-lint) until C34 lands. Hold W13 until then.
- T57 (round 69): its scout's candidate list (scratchpad t57/files.txt) starts with asset_capture_test.gd, the only bool-first _check among the 12 tests W13 edits (line 21). W13 must change that file's line 5 (const MaterialSlots := preload("res://src/presentation/material_slots.gd")) because the git mv breaks the path. Either T57 drops asset_capture_test.gd from its 28, or W13 lands first and T57 rebases.
- C35 (round 69): its scout's draft patch (scratchpad c35/patch.py and c35-apply.py) adds '_patch_noise = null' to the reset in src/world/park/park_terrain.gd, and its L14 drop list names park_terrain.gd:_patch_noise. W13 must change park_terrain.gd:8 (the MaterialSlots preload path). That puts the same file in two units. Either C35 leaves _patch_noise for a later round, or C35 lands first and W13 rebases (the edits are one line each, at different places). C35 also needs a --write-baseline (L14 drops), so C35 and W13 both regenerate scripts/sketch-lint.baseline.json after C34. The Gate must run them in order, or regenerate the baseline itself when it stacks the second.
- C35's draft does not edit palette_materials.gd, recipe_props.gd or core/model_file.gd: they appear only in its 'files with an existing reset' list. Confirm this against C35's final scope, because W13 edits all three.
- There is no file overlap with G68, G69, T55, T56, C34 (other than the baseline), F6, G70, G71 or D22. None of the tests W13 edits is in T56's list. D22's citation check does not read LANDMARK-CARDS.md or docs/promises/W1-136.md: park_schema_test.gd's LINE_CITATION scans only design-v3/park/stages, and scripts/check-docs.mjs has no citation stage for these pages. Neither page is in scripts/ci/dated-records.json.

**The plan the check recommends.** The code plan holds as scoped. Three changes make it smaller or safer.

(1) In park_recipes.gd, delete the Placer's inner `const Slots := preload(...)` at line 1773. Point its two uses (1827-1828, Slots.SLOTS and Slots.row) at the new top-level MaterialSlots const, which inner classes can read. Otherwise the file preloads material_slots.gd twice. This removes a line the move would otherwise keep, and the leave-list item goes away.

(2) Keep the two moved checks in material_slots_test.gd as planned. Keep them in the same order, with the labels unchanged.

(3) For the keep-clear decision (prerequisite 2 of WORLD-11), do not recommend park_stamps.gd, because it is hashed into all 7 committed park bakes and moving the zones there forces a rebake of every park. Recommend option (c) instead: a new leaf, src/world/park/keep_clear.gd, that may preload only park_stamps.gd (which loads nothing, so no L16 loop). It holds ROUTE_LANE_HALF_M, DROP_IN, LANDMARK, clear_zones, spans_park, _zone, _v2 and in_clear. It also owns GREYBOX, so the copy in park_schema.gd:86 and ParkRecipes.GREYBOX (read by park_map.gd:371 and :376) collapse to one owner. Callers repoint in the WORLD-11 unit: park_props.gd, perch_points.gd, bowl_approach.gd, tools/matchup_lab.gd, tools/park_props_plan.gd, tests/support/park_ground.gd and the tests. The fallback is to leave the zones in park_recipes until the anchor move; the Callable option is still rejected.

Everything else stands. ModelFile is a sound home for META_FADE: it is a class_name, it is already used by class name in 14 tests, it needs no new preloads and it adds no L20 pair. world is the lowest layer that can hold material_slots.gd, because core_upward_loads_case rules out core over the src/presentation/*.gdshader strings. Leave the 'src/presentation/recipe_props.gd' entry in the tools/asset_capture.gd _hashes list unchanged. No checked-in file stores those keys; the only hits are the list itself and mesh_primitive_owners_case.

**What the brief must carry.**
- Hold: start only after C34 lands, because it owns scripts/sketch-lint.baseline.json. Then run `npm run sketch:lint -- --write-baseline` once. The diff must be exactly the 5 L20 deletions (247 to 242), with L16=112, L14=127 and every other count unchanged. If C35 lands first, rebase W13 onto it and rerun --write-baseline.
- File claims to settle at the Gate before dispatch. asset_capture_test.gd stays out of T57's 28, or W13 lands first. park_terrain.gd's _patch_noise reset stays out of C35, or C35 lands first and W13 rebases. No two round-69 units may own the same file.
- In park_recipes.gd, delete the Placer's inner `const Slots := preload(...)` (line 1773) and use the top-level MaterialSlots at 1827-1828, so the file preloads material_slots.gd once.
- LANDMARK-CARDS.md:34 names `SLOTS` in `src/world/material_slots.gd` with no line range. W1-136.md:14 and landmarks.py:23 change the path only. Do not edit docs/decisions.tsv:378, docs/art/reference/GROUNDING.md or the structure-sweep records core.md, world.md and visuals-fx.md (frozen or log). Filename-only mentions without a path need no change: W1-138.md:33, TITLE-INTROS.md:64, wog_signal.gdshader:32, camp.PROVENANCE.txt:10 and colour_cvd_test.gd:26.
- The 5 tests that read RecipeProps.META_FADE (cog_ui:142, dig_scenery:126, dress_arb:234-235, spillway_scenery:522 and recipe_props_test) keep their RecipeProps preload, because each still uses shell_rows, base or steel_views. Only the META_FADE reference changes, to ModelFile.META_FADE.
- Add these to the focused tests: tests/unit_suite_test.gd for world_constants_case, whose line 73 pins that only model_kit.gd under src/world declares `func _slot_material(`. The moved public `func slot_material(` has no underscore and does not match, but run it to prove that. Also add graphics_preset_test.gd (it sets the literal 'recipe_fade' at line 30), park_bake_fresh_test.gd as a guard that no park stamp or bake input changed, and table_invariants_test.gd (its look-texture labels use get_file(), so they stay unchanged).
- Proof that nothing moved: `git diff -M --stat BASE HEAD` shows material_slots.gd as a rename at high similarity that keeps uid://byh5dcdp1uojk. `git grep -n -P 'RecipeProps\.(META_FADE|is_slot_role|slot_material)|presentation/material_slots' HEAD -- sketches/core-loop docs` returns 0 outside frozen records. `git grep -c '"recipe_fade"' -- sketches/core-loop/src` returns 1 at both BASE and HEAD. palette_materials_pin_test passes unchanged.
- Rules restated for the writer: add no comments; the push_error prefix changes from 'recipe_props:' to 'material_slots:' (no test or player sees it; git grep finds 0 pins); do not edit package.json; run every Godot, test and lint command in the foreground. Godot runs only with a scratch HOME.
- For the Gate's decision record: the keep-clear zones should not go into park_stamps.gd. tools/park_bake.gd:7 TOOL_FILES hashes it into 7 committed bake.json files, which park_bake_fresh_test, park_graph_test and park_park_crown_test pin as fresh. Record option (c), a new leaf src/world/park/keep_clear.gd that owns GREYBOX, as a call Andrew can overturn.
