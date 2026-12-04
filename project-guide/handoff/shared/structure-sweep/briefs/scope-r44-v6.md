# Scope of unit V6, round 44

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** V6 (first slice): every string-name private reach in src/presentation and src/ui is replaced by a public call on its owner (the one exception is bake_warm.gd, which is left), the title intro stops reaching into title_stage, graphics_preset stops calling _sync_dressing (this closes the live part of LEAD-62), and a source-scan guard blocks new string-name private reaches. Base: the tip after S9, C14 and B9 land (554102e28 plus those three).

**Why.** The string reaches are the risky kind. If an owner renames its private var, get("_x") quietly returns null and the picture stops drawing with no error. VM-03 flagged this risk. Eight of the nine string reaches at the tip have a one-line public fix, and two owners already have the public call (player_ball.frozen() and waking.arena_center()). Most of VM-03's original evidence is gone: the w50 reads of actives _kinds and relic_swaps are no longer in the code. LEAD-116 has landed (W7), and the hero_assets part of LEAD-62 is gone (H2). What is still live is the w50 cartridge reach, the park_props reaches (now LEAD-190 plus Terrain._park_ground_at, which F3's landing frees), title_intro_player into title_stage (8 sites), and graphics_preset into _sync_dressing (K2 has landed and did not take it). None of the in-scope reaches is on a test-only path. All of them run in live code.

**Files it would change.**
- sketches/core-loop/src/presentation/w50_asset_hooks.gd
- sketches/core-loop/src/build/consumables.gd
- sketches/core-loop/src/presentation/arena_waking_dress.gd
- sketches/core-loop/src/boss/stub_boss.gd
- sketches/core-loop/src/boss/waking.gd
- sketches/core-loop/src/presentation/cosmetic_presentation.gd
- sketches/core-loop/src/presentation/companion_body.gd
- sketches/core-loop/src/core/cosmetics.gd
- sketches/core-loop/src/ui/hud.gd
- sketches/core-loop/src/boss/boss.gd
- sketches/core-loop/src/ui/key_glyphs.gd
- sketches/core-loop/src/ui/class_preview.gd
- sketches/core-loop/src/ui/class_card.gd
- sketches/core-loop/src/presentation/title_intro_player.gd
- sketches/core-loop/src/presentation/title_stage.gd
- sketches/core-loop/src/presentation/graphics_preset.gd
- sketches/core-loop/src/presentation/dig_fx.gd
- sketches/core-loop/src/presentation/dig_scenery.gd
- sketches/core-loop/src/presentation/highdraft_fx.gd
- sketches/core-loop/src/presentation/presentation.gd
- sketches/core-loop/src/presentation/world_fx/world_fx.gd
- sketches/core-loop/tests/title_intros_test.gd
- sketches/core-loop/tests/title_stage_test.gd
- sketches/core-loop/tests/dig_scenery_test.gd
- sketches/core-loop/tests/hunt_hl_registry_test.gd
- sketches/core-loop/tests/pilot_antics_test.gd
- sketches/core-loop/tests/unit/world_reach_ins_case.gd

**Searches it ran.**
- All searches ran on tip 554102e28. String reaches: git grep -n -P '(\.get|\.set|\.call|\.has_method|\.callv|\.call_deferred|\.has|\bget|\bset|has_method|call)\(\s*"_[a-z]' <tip> -- sketches/core-loop/src/presentation sketches/core-loop/src/ui printed 9 lines: arena_waking_dress.gd:502 get("_part_nodes"), bake_warm.gd:329 call("_parts"), cosmetic_presentation.gd:88 and :239 get("_model"), w50_asset_hooks.gd:263 get and :264 set("_cartridge_node"), ui/class_preview.gd:234 get("_profile"), ui/hud.gd:915 get("_phases"), ui/key_glyphs.gd:162 get("_frozen"). By owner: Consumables.Cradle 2 (1 get, 1 set); stub_boss 1 get; companion_body 2 get; the static _parts() of 35 combat and world scripts 1 call; boss.gd 1 get; player_ball 1 get; class_card 1 get. Index reaches (`["_x"]`): 0.
- Every underscore-led string literal: git grep -c -P '"_[a-z][a-z_0-9]*"' over the same two folders gives 86 hits in 17 files. Apart from the 9 above, they are suffix building (rows.gd, machine_fx.gd, density.gd and others), 62 "fn" names in sound_twins.gd's source-scan table (data, not calls), and moss_bubble.gd's 4 tween_property(self, "_pop"/"_spin") calls on itself.
- Direct reaches: git grep -n -P '(?<![\w"])(?!self\.)[A-Za-z_][A-Za-z0-9_]*(\(\))?\._[a-z][a-z_0-9]*' over the same folders gives 112 lines in 36 files (one is WORLD-FX.md). About 67 are a script reaching into its own instance (new() factories, `const X := preload(<self>)`, field_notes' inner TabStrip), which is not a violation. The 44 cross-module lines, by owner: title_stage 8 from title_intro_player (_environment 1, _warn 3, _freeze_visual 3, _frame 1); seven dressing hosts' _sync_dressing 2 from graphics_preset.gd:58 and :67; waking.gd 4 from arena_waking_dress (_center 1, _floor_bodies 3); core/cosmetics.gd _warn 5 from cosmetic_presentation; map_highdraft(.gd/_crown.gd) 11 from highdraft_scenery (_islands 5, _bridges 2, _ramps 2, _posts 2); park_sites._keepouts 2 lines (3 occurrences) and Terrain._park_ground_at 1, both from park_props; codex_banner._next 1 from presentation.gd:329. In ui: core/companion._row 2 (companion_panel); companion_body._fallback 1 and HighdraftScenery._sky_material 1 (ending_sequence); cosmetic_presentation._decal and _apply_decal 2 (customize_page); progress._earn 1 (customize_page:537); flow._persist_companion 1 (workshop:126); customize_page._open_from_camp 1 and game._screen_key 1 (screens).
- LEAD-62 live check: git grep -n _add_crack -- src returns 0, so H2 finished it. git grep -n -w _sync_dressing returns 7 definitions, 4 internal calls, 2 graphics_preset calls, 3 test calls and 1 test double. K2 has landed (PR 1390) and did not take it, so it is free now.
- LEAD-116 leftovers: git grep -n -w _park_ground_at returns terrain.gd:766 and :817 plus park_props.gd:211. F3 has landed (PR 1389), so this is free. git grep -n -w _keepouts returns park_sites.gd (4), park_props.gd:153 and :234, and park_props_test.gd:410 and :662. That is LEAD-190, which is open and owned by no unit.
- Lint: scripts/sketch-lint.mjs has no private-reach rule. Its rules L1 to L24 cover wall clock, raw writes, tuning keys, lights (L6), SIM_READS (L8), HAND_MOVED (L10) and similar. scripts/sketch-lint.baseline.json has no entry for any of these reaches. The reach guards are the source-scan tests tests/unit/world_reach_ins_case.gd and tests/unit/warden_reach_ins_case.gd.
- Formal pages: git grep over .agents/skills/scrapkeep-verify-formal shows Rewards.tla:125-146 and references/rewards-coverage.md:44-45 citing progress._earn and flow._persist_companion by name. BrindleReel.tla models boss.gd. SKILL.md lists boss.gd among the files that call for the formal skill. No other in-scope reach touches modelled state.
- Name collisions: git grep for floor_bodies|weak_parts|hold_cartridge|fight_phases|body_model|freeze_visual as public names returns nothing. title_stage.gd declares no warn, frame, environment or freeze_visual. stage_map.gd, map_highdraft.gd and map_highdraft_crown.gd declare no islands, bridges, ramps or posts.
- Live pages: git grep over *.md, *.json and *.tsv for the names this slice renames finds no live page citing them. The only hits are frozen survey pages listed in scripts/ci/dated-records.json, which must not be edited.
- In-flight overlap: diffing S9 head 090ae4091 against its merge-base shows S9 edits waking.gd (one hunk at :934-938, the seal cue audio lookup). C14 head 608429114 edits scripts/sketch-lint.baseline.json and hero_assets.gd, neither of which this slice touches. B9 touches tools/bot_driver.gd and tests/bot_*, which do not overlap. P3: git grep -l palette_materials.gd -- src outside presentation and ui gives 53 files, and these include boss.gd, stub_boss.gd and build/consumables.gd from this slice (terrain.gd belongs to the later slice).

**Parts.**
- **1. Consumables cradle (w50_asset_hooks to build/consumables.gd).** Give Consumables.Cradle a public func hold_cartridge(node: Node3D) that does `_cartridge_node = node`. In W50AssetHooks.dress_consumable_drop, replace `if drop.get("_cartridge_node") != null or drop.has_method("step"): drop.set("_cartridge_node", model)` with `if drop.has_method("hold_cartridge"): drop.hold_cartridge(model)`. Only Cradle names itself ConsumableDrop_, and the dresser is reached only for that prefix. The test w50_3d_assets_test.gd:198-212 already uses a real Cradle and still reads cradle._cartridge_node; leave that test as it is.
- **2. Waking arena dress (arena_waking_dress to waking.gd and stub_boss.gd).** Add func weak_parts() -> Dictionary: return _part_nodes to stub_boss.gd (the same object, not a copy) and func floor_bodies() -> Dictionary: return _floor_bodies to waking.gd. In arena_waking_dress: line 112 `owner_module._center` becomes `owner_module.arena_center()`, which already exists at waking.gd:242 and is what boss/waking_dress.gd:64 uses. Lines 246, 247 and 290 read module.floor_bodies(). Line 502 becomes `var nodes = module.weak_parts() if module.has_method("weak_parts") else null`, or the writer drops the guard if module is always a stub_boss child. Keep the `nodes is Dictionary` check. waking.gd is shared with S9, but S9's hunk is at :934 and does not collide.
- **3. Cosmetic presentation (to companion_body.gd and core/cosmetics.gd).** Add a public getter on companion_body.gd that returns _model. Do not name it model(): seat_for_capture declares a local `var model` at :110, so use a name such as body_model(). At cosmetic_presentation.gd:88 and :239, replace body.get("_model") with that getter. Only companion_body.gd names a node "CompanionBody" (git grep '"CompanionBody"'). Rename Cosmetics._warn to warn (its definition, 2 internal calls and the 5 calls in cosmetic_presentation at :180, :284, :315, :394 and :399). No test calls Cosmetics._warn.
- **4. UI string reaches (hud, key_glyphs, class_preview).** hud.gd:915: add func fight_phases() -> FightPhases: return _phases to boss.gd, and have _arena_phases read `boss.fight_phases() if boss != null and boss.has_method("fight_phases") else null`. Other bosses have no _phases, so the null result stays the same. key_glyphs.gd:162: use `not player.frozen()`. player_ball.gd:320 already has frozen(), and view_of is only ever given the real player, since it already calls verb_ready, mount_ready and kit. class_preview.gd:231-240: delete the ancestor walk and read a public `var profile` on the preview, which class_card.bind_profile sets (`preview.profile = profile`) before _show_paint sets paint_id. class_card.gd:516 is the only place that sets paint_id. Cards are built only by screens.gd:1760, and no ancestor of them declares _profile, so pushing the profile in is equivalent to walking up for it. If no test catches this, pin it first: a bound card with an equipped shell variant shows that variant.
- **5. Title intro (title_intro_player to title_stage, the free part of LEAD-62).** In title_stage.gd, rename _warn to warn, _freeze_visual to freeze_visual, _frame to frame and _environment to environment. Update every internal caller: _frame at 3 calls, _warn at 5, _freeze_visual at 4, and _environment at about 16 lines. Update the 8 reaches in title_intro_player.gd (:93, :321, :323, :344, :360, :371, :377 and :627), plus the two tests that read display._environment (title_intros_test.gd:228 and title_stage_test.gd:68). Do not fold warn into visual_scene: _shell warns on path "" without calling visual_scene, so folding it in changes behaviour.
- **6. Dressing hosts (graphics_preset to 7 hosts; with part 5 this closes LEAD-62).** Rename _sync_dressing to sync_dressing in arena_waking_dress.gd:118, dig_fx.gd:164 (and its internal calls at :135 and :161), dig_scenery.gd:344 (an inner class), highdraft_fx.gd:237, presentation.gd:396, title_stage.gd:254 (and its calls at :185 and :237) and world_fx/world_fx.gd:184. Update the two calls in graphics_preset.gd at :58 and :67, the test double in tests/hunt_hl_registry_test.gd:11, and the test calls at dig_scenery_test.gd:238 and pilot_antics_test.gd:381 and :384. If a host is missed, the result is a loud 'nonexistent function' error, not a silent failure.
- **7. Guard.** Add rows to tests/unit/world_reach_ins_case.gd. That file already holds the src-wide reach rows (screens._press, sites._cells). Reuse SourceScan.matching and SourceScan.search; do not add a lint rule, which would touch scripts/sketch-lint.mjs and its baseline, and both are in C14's and G32's ground. Rows: (a) SourceScan.matching(t, ["res://src/presentation", "res://src/ui"], "\\.(?:get|set|call|callv|has_method)\\(\\s*&?\"_[a-z]") equals ["res://src/presentation/bake_warm.gd"]; (b) a fixture control showing that the same pattern finds a planted `module.get("_part_nodes")` line, which answers LEAD-190's complaint that guard rows have no failing fixture; (c) no `host\\._[a-z]` and no `\\._sync_dressing\\b` in res://src.

**Left, with reasons.**
- bake_warm.gd:329 item.call("_parts"): every enemy and world script has a static _parts() (35 scripts, 86 internal calls). Making it public means renaming across about 37 files, most of them in P3's ground, for one reach. Leave it as the guard's single allowed entry and record it as a new lead.
- Second slice, a later unit and not this one. Direct reaches: highdraft_scenery into map_highdraft(.gd/_crown.gd) _islands, _bridges, _ramps and _posts (11 lines; these are template methods the crown overrides, and 5 test sites); park_props into ParkSites._keepouts (LEAD-190, plus park_props_test.gd:410 and :662) and into Terrain._park_ground_at (terrain.gd is a P3 file); presentation.gd into codex_banner._next; and in ui, companion._row, ending_sequence's companion_body._fallback and HighdraftScenery._sky_material, customize_page into cosmetic_presentation._decal and _apply_decal, and screens into customize_page._open_from_camp.
- ui into core, where the formal pages cite the names: customize_page.gd:537 progress._earn and workshop.gd:126 flow._persist_companion. Rewards.tla:125-146 and rewards-coverage.md:44-45 cite both names, so a rename has to update the formal page in the same unit and rerun the Rewards model. That belongs in its own unit.
- screens.gd:1349 game._screen_key: about 190 test call sites use it. Renaming it is a test-wide change with no value for presentation.
- Tests that read private members, such as w50_3d_assets_test's cradle._cartridge_node, arena_waking_dress_test's and boss_codex_detectors_test's mod._floor_bodies, and boss_weak_parts_test's mod._part_nodes: the writer rules allow a test change only to follow a rename, so these stay.
- About 67 same-script reaches (new()._x, a script that preloads itself, inner classes): they are not violations.

**Done looks like.** The string-reach grep over src/presentation and src/ui returns only bake_warm.gd:329. git grep -n -P 'host\._|\._sync_dressing\b|_cartridge_node\"|\"_part_nodes\"|\"_model\"|\"_phases\"|\"_frozen\"|\"_profile\"' -- sketches/core-loop/src returns nothing. resolver._warn and owner_module._center are gone. The new guard rows in world_reach_ins_case.gd pass, and its fixture control fails on a planted line. No test's expected value has changed. No comments are added. The replaced private names (_warn, _freeze_visual, _frame, _environment and _sync_dressing in their owners, and Cosmetics._warn) are deleted, not kept as wrappers. One plain `npm run sketch:fast -- --base origin/entropy/gate` and `npm run sketch:lint` are green. In the same turn the coordinator marks VM-03 and LEAD-62 as landed by V6, or for VM-03 notes the second slice, and records the bake_warm _parts protocol as a new lead.

**Focused tests.**
- tests/w50_3d_assets_test.gd
- tests/arena_waking_dress_test.gd
- tests/boss_weak_parts_test.gd
- tests/boss_weak_points_test.gd
- tests/slice2_dig_waking_craft_test.gd
- tests/customization_presentation_test.gd
- tests/fub_companion_paint_test.gd
- tests/companion_body_test.gd
- tests/cosmetic_apply_test.gd
- tests/hud_phase_read_test.gd
- tests/boss_plate_test.gd
- tests/ui_skill_bar_test.gd
- tests/harpoon_canon_test.gd
- tests/warden_smash_prompt_test.gd
- tests/ui_class_card_test.gd
- tests/shell_layers_test.gd
- tests/class_preview_pilot_test.gd
- tests/title_intros_test.gd
- tests/title_stage_test.gd
- tests/pilot_antics_test.gd
- tests/hunt_hl_registry_test.gd
- tests/dig_scenery_test.gd
- tests/unit/world_reach_ins_case.gd (through its unit runner)

**Risks.**
- File overlap with P3 (LEAD-143): boss.gd, stub_boss.gd and build/consumables.gd are in P3's 53 files. V6 only adds one small getter or method to each, far from the preload lines and PaletteMaterials calls that P3 edits. Land V6 first, since it is smaller; P3's writer rebases. G32 (scripts/), T14 (matchup_lab, lamp_swarm, display_owner_case) and D6 (park_pit.json, design pages, combat/README) share no file with this slice.
- Shared with in-flight S9: waking.gd (S9's hunk is at :934; V6 adds floor_bodies() elsewhere). C14 and B9 share no file with this slice. Plan against the tree after all three land.
- class_preview: going from walking up to the profile to having class_card push it in is equivalent only if no ancestor of a class card holds a non-null _profile. At the tip only screens.gd:1760 builds cards, and neither screens nor game declares _profile. Pin it with a test before refactoring if none covers the variant shown on a bound card.
- boss.gd is on the formal skill's file list (BrindleReel). A read-only getter changes no modelled state; the writer should say so in the PR text.
- companion_body getter name: model() could clash with the local `var model` at :110 (GDScript shadowing warning), so pick a different name.
- Part 6's rename runs through presentation.gd, which many tests load, so the plain sketch:fast call will pick a large set. Budget for one long run.

**Not settled.**
- Whether GDScript 4.7.2 warns when a local variable shadows a member function. I did not settle this by reading, and the brief says to pick a non-clashing name.
- Whether a test already pins the shell variant a bound ClassCard's preview shows. The grep found preview.variant set directly in shell_layers_test.gd:400 and :410, but not through bind_profile. The writer must check and pin it if needed.
- Whether the unit runner that loads world_reach_ins_case.gd is picked by sketch:fast when only src files change. G12's source_scan rule says scans of whole folders are picked, but I did not run it.
- Whether part 6 should stay in this slice. It is mechanical (about 17 lines in 11 files) and it closes LEAD-62. If the coordinator wants a smaller unit, move it to the second slice; parts 1 to 5 and 7 stand on their own.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- tests/pilot_antics_test.gd:397, :404, :408, :416, :423 and :429 call display._frame() on the real title stage (line 43: var display = game.presentation.title_stage). Part 5 renames TitleStage._frame to frame and lists only title_intros_test.gd:228 and title_stage_test.gd:68 as test followers, so a writer who follows the brief's list will see pilot_antics_test fail with 'Nonexistent function _frame'. Search used: git grep -n -P '\b[a-z_]+\._(environment|warn|freeze_visual|frame)\b' on tip 554102e28 over sketches/core-loop. Of the six hits, the pilot_antics ones are the only title_stage calls the brief leaves out; the other _frame hits belong to other classes (BuildRead, player_fx, boss weak parts, park sockets and the Blender scripts). git grep -o 'display\._[a-z_]+' over tests counts display._frame 6, display._environment 3 and display._sync_dressing 2.
- title_stage.gd calls _frame internally 4 times (lines 149, 236, 296 and 352), not 3. _environment appears on 19 lines in title_stage.gd (1 declaration and 18 uses), not about 16. The writer must rename every one, and the brief's counts are too low.

**Claims in the scope that are wrong.**
- Part 4 says key_glyphs.gd:162 is in view_of. The reach is actually in static ultimate_ready(player) at :158-162, which only view_of calls (at :172). The fix is the same and the brief should name the right function. Search used: git grep -n -w ultimate_ready gives one src caller, key_glyphs.gd:172.
- Part 5 says _frame has 3 internal calls. It has 4 (149, 236, 296, 352). Part 5 also gives about 16 lines for _environment, but the count is 19.
- Unsettled item 3 (whether sketch:fast picks world_reach_ins_case.gd) is settled. tests/unit_suite_test.gd is in ALWAYS in scripts/sketch-fast.mjs (line 105), and it loads every case under res://tests/unit/, so the guard runs on every plain sketch:fast call.
- Part 2 offers to keep a has_method guard on module.weak_parts(). The only caller of ArenaWakingDress.attach is waking.gd:138 (attach(self)), and waking.gd extends res://src/boss/stub_boss.gd, so module is always a StubBoss. The has_method guard and the `nodes is Dictionary` check can both go. The is_instance_valid(module) check stays.

**Overlap with the unit in flight.**
- S9 (090ae4091) and src/boss/waking.gd: S9 changes one hunk at :934-938 (_step_seal_cue now uses ctx.audio()). V6 adds floor_bodies() somewhere else in the file, so the two do not collide.
- S9 adds a row to tests/unit/sound_boundaries_case.gd. That row pins res://src/presentation/companion_body.gd and res://src/presentation/title_stage.gd, by exact file list, as files that match its audio-lookup pattern. V6 edits both files and must leave their Presentation/audio lookup lines alone, or S9's guard goes red.
- S9 also edits src/ui/moss_bubble.gd, ability_bar.gd and workshop.gd. V6 does not touch these. moss_bubble's tween_property(self, "_pop"/"_spin") calls do not match the new guard's .get/.set/.call/.callv/.has_method pattern.
- C14 (608429114) adds src/presentation/beacon_look.gd. I grepped it and it has no private reach and no register_dressing_host call, so guard row (a) stays green after C14 lands. C14 also edits game.gd, hero_assets.gd, combat.gd and the lint baseline, none of which V6 touches.
- B9 (origin/entropy/b9-bot-cadence-hand) edits tools/bot_driver.gd, tools/bot_cadence.gd, three tests (bot_cadence_band, bot_skill_bar, weapon_driver), scripts/challenge/* and the lint baseline. None of these is a V6 file, and none calls KeyGlyphs or reads _frozen.
- P3: src/boss/boss.gd, src/boss/stub_boss.gd and src/build/consumables.gd are among the 53 non-presentation, non-ui files that load palette_materials.gd. I found 55 with presentation excluded; 2 of those are in src/ui (build_read.gd and ending_sequence.gd), which V6 does not touch. V6 only adds one small public method to each shared file, so land V6 first and P3 rebases.
- G32, T14 and D6 share no file with V6. T14's LEAD-241 touches lamp_swarm and the batch driver, and LEAD-244 touches display_owner_case. G32 works in scripts/sketch-fast*, the hook and timings.json. D6 works in park_pit.json, design pages and combat/README. Note for D6: tests/consumed_light_test.gd cites arena_waking_dress.gd by line numbers (:22, :169, :265-267, :336-339) that are already stale. V6's edits to that file replace lines one for one, and its only deletion is at about :503, below every cited line, so V6 does not make those citations worse.

**The plan the check recommends.** The plan holds in shape. It needs a corrected caller list and has two places where less code will do.

(1) Part 4, class_preview. Delete ClassPreview._sync_variant and its call in the paint_id setter. Also drop class_preview's Cosmetics and CosmeticWear preloads, since _sync_variant is the only thing that uses them (grep shows they are used only at :236-237). Then have ClassCard._show_paint set preview.variant itself from its own _profile, after it sets preview.paint_id and only when _profile != null: `var worn := CosmeticWear.worn(_profile, def.id, "shell")` followed by `preview.variant = String(Cosmetics.row(worn).get("asset", "")) if worn != "" else ""`. This adds no public `profile` field to the preview, and the card already owns the profile, CosmeticWear and Cosmetics. Set paint_id first and variant second. The variant setter calls _refit_shell, which ends with _paint_shell and builds with the new _tints(), so the end state matches today's walk, where paint_id's setter ran _sync_variant (refit) and then _paint_shell. Tests that set paint_id on a bare preview (cosmetic_apply_test:195, shell_layers_test:399, hero_assets_missing_glb_test:168 and :188) have no ancestor holding _profile, so they behave the same. One edge case: a def without a shell has _core == null, so today variant stays unchanged. Under this change the value is stored but nothing reads it. If the coordinator wants exact parity there, keep the scope's version (a pushed profile field).

(2) Part 2. Call module.weak_parts() and module.floor_bodies() directly, with no has_method guard and no `is Dictionary` check, because module is always a Waking (see wrong_claims).

(3) Part 3. I considered replacing Cosmetics._warn and TitleStage._warn with ModelFile.warn and rejected it. ModelFile keeps one global _warned set under a lock, Cosmetics also keeps a static _warning_counts, and the dedupe scope would change. Keep the renames.

Everything else stands as the scope says: parts 1, 3, 5 and 6, the bake_warm exception, and the leave list.

**What the brief must carry.**
- Part 5 test followers: add tests/pilot_antics_test.gd:397, :404, :408, :416, :423 and :429 (display._frame() becomes display.frame()), next to :381 and :384 (_sync_dressing). Fix the internal counts to 4 _frame calls and 19 _environment lines in title_stage.gd. Tell the writer to rerun `git grep -n -w -P '_frame|_environment|_warn|_freeze_visual|_sync_dressing' -- sketches/core-loop` after the rename and to treat the list in the brief as a floor, not the full set.
- Name the reach in key_glyphs correctly: it is in static func ultimate_ready(player) (:158-162), whose only caller is view_of (:172). The callers of view_of (key_glyphs:348 game.player, harpoon_canon_test:527, ui_skill_bar_test:349/367/380, warden_smash_prompt_test:52) all pass the real player, and player_ball.gd:320 already has frozen().
- Part 2: module is always a Waking (attach's only caller is waking.gd:138, and waking extends stub_boss.gd). Drop the has_method guard and the `nodes is Dictionary` check. Keep the is_instance_valid(module) check. Keep line counts above :340 in arena_waking_dress.gd unchanged, because consumed_light_test.gd cites lines there.
- S9 lands a guard in tests/unit/sound_boundaries_case.gd that names companion_body.gd and title_stage.gd as files matching its audio-lookup pattern. Do not reword their Presentation/audio lines while renaming in those files.
- Guard placement: world_reach_ins_case.gd runs inside tests/unit_suite_test.gd, which is in sketch-fast's ALWAYS list, so no extra --test call is needed for the guard. For row (a), use SourceScan.matching(t, ["res://src/presentation", "res://src/ui"], ...) and expect ["res://src/presentation/bake_warm.gd"]. Write row (b)'s fixture with SourceScan.search on a planted string, the way the file's existing fixture-control rows do.
- Add these to the focused tests: tests/graphics_preset_test.gd, tests/dig_fx_test.gd, tests/highdraft_fx_test.gd, tests/air_preset_follow_test.gd, tests/world_fx_dressing_test.gd and tests/ui_locked_card_test.gd plus tests/pilot_pick_words_test.gd (both call bind_profile on a real card). Also add tests/consumables_test.gd, because the Cradle changes.
- Pin before changing class_preview or class_card: no test drives a bound ClassCard with an equipped shell variant through bind_profile. ui_locked_card_test and pilot_pick_words_test call bind_profile but never read preview.variant, and shell_layers_test sets preview.variant directly. Add a test where a card bound to a profile wearing a shell variant shows that variant on preview.variant, and see it pass on the unchanged code first.
- Name the new public calls in the brief: Consumables.Cradle.hold_cartridge(node), StubBoss.weak_parts(), Waking.floor_bodies(), CompanionBody.body_model() (not model(), because seat_for_capture declares a local `var model` at :110), Cosmetics.warn, Boss.fight_phases(), and TitleStage.warn / freeze_visual / frame / environment. I grepped each name and none collides in its owner. boss.gd is BrindleReel's covered file: say in the pull request that the getter changes no modelled state, and do not touch _spawn_pickup (BASE_LOGIC_SHA). model-receipts.test.mjs is unaffected, since no spec or coverage page cites a renamed name.
- Lint: the plan adds and removes no preload, so the L16 cycle baseline and the L11 count for class_preview.gd (10) stay as they are. If the writer takes the class_card alternative, confirm that the moved `worn != ""` compare is not counted as an L11 raw-id site. idLiteral only matches map and pilot ids, so it should not be counted, but run npm run sketch:lint to be sure. scripts/sketch-lint.baseline.json must not be edited, because C14, B9 and G32 all touch it.
