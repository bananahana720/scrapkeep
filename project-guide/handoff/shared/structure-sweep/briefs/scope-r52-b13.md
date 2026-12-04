# Scope of unit B13, round 52

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** B13: delete Dispatcher's three unread warm-up caches (LEAD-301) and trace the untraced L14 statics in dispatcher.gd and activities.gd (LEAD-303). Base: integration tip 0843f6bc14b50c7eb2ed6c9d0a5326aba70c6b00. This is a delete unit: the brief must name what gets deleted (ruling es).

**Why.** LEAD-301 holds. src/combat/dispatcher.gd builds two mesh caches at warm-up that nothing reads. `_get_mast_meshes` (lines 174-200) fills `_mast_meshes` through `_append_box` (144-171), and `_get_pod_mesh` (122-127) fills `_pod_mesh`. The game draws the mast and pod from different code: `_build_mast` (323-342) uses `EnemyBossCraft.dispatch_mast_assembly` and `apply_dispatch_mast_materials`, and `_pose` (628-636) uses `EnemyBossCraft.dispatch_pod` and `apply_dispatch_pod_materials`. `_pod_mat` (130-133) is built only so that `PaletteMaterials.solid(Palette.BRASS, 0.6)` runs once. Its one lasting effect is that `PaletteMaterials.surface_grain` (palette_materials.gd 417-438) builds the shared textures `_grain_normal`, `_grain_rough` and `_grime` if nothing has built them yet. `brass_finish` and the emission settings change only the throwaway material. One direct `PaletteMaterials.solid(...)` call in `warm_shared` therefore leaves the same shared state, and about 75 lines and three statics go. That takes three lines off the L14 list and the dispatcher row off `mesh_primitive_owners_case`.

LEAD-303 needs no code change. All seven statics that survive are safe to share between warm-batched test files (evidence under "unsettled" and "parts"). The unit records that in the PR, so that L14 list is traced and the lead can close.

**Files it would change.**
- sketches/core-loop/src/combat/dispatcher.gd
- sketches/core-loop/tests/unit/mesh_primitive_owners_case.gd
- scripts/sketch-lint.baseline.json (only lines 63-65: the dispatcher.gd entries for _mast_meshes, _pod_mat and _pod_mesh in the L14 list)

**Searches it ran.**
- TIP=0843f6bc14b50c7eb2ed6c9d0a5326aba70c6b00. Every search ran with git grep -n -P at ${TIP}. Hit counts are for the whole repository (excluding .glb), then src/tests/tools:
- '\b_mast_meshes\b': 7 in all. 4 in dispatcher.gd (77 decl, 176, 177, 199), 1 in scripts/sketch-lint.baseline.json:63, 2 in pool.tsv. No hits in tests or tools.
- '\b_get_mast_meshes\b': 2, both in dispatcher.gd (93 in warm_shared, 174 the definition).
- '\b_pod_mesh\b': 9. 6 in dispatcher.gd, baseline:65, and 2 rows in pool.tsv. The .glb and mesh_census.pin hits for act_*_pod_mesh are unrelated names. No hits in tests or tools.
- '\b_get_pod_mesh\b': 2, both in dispatcher.gd (94, 122).
- '\b_pod_mat\b': 7. 4 in dispatcher.gd, baseline:64, and pool rows. No hits in tests or tools.
- '\b_get_pod_mat\b': 2, both in dispatcher.gd (95, 130).
- '\b_append_box\b': 46. In dispatcher.gd only lines 144 and 184-194. vista_megastructures.gd has its own unrelated _append_box with a Transform3D signature. tests/unit/mesh_primitive_owners_case.gd:9 has the exact-equality DECLARED row "src/combat/dispatcher.gd": ["_append_box"], and the file's NAME regex is the other test hit. The survey page visuals-meshes.md cites it 3 times; it is a kept-as-written survey, so leave it.
- 'warm_shared': callers are only combat.gd:1424 (inside drain_dig_burst, behind the per-instance _dispatcher_warmed) and tests/dig_combat_test.gd:364. The core.md survey's mention of beacon.gd calling it is stale, since beacon.gd no longer does.
- 'PaletteMaterials\.solid\(': 215 call sites in 81 src files. 'surface_grain' has 25 hits, and the grain is pinned directly in tests/palette_materials_pin_test.gd:57,133.
- 'drain_complete|_dig_drain_pending|_dispatcher_warmed|reset_drain' in tests and tools: only dig_combat_test.gd (89-101, 355-361) and test_batch_driver.gd:246.
- 'combat/dispatcher\.gd' in tests, tools and scripts: these pins name the file, and B13 touches none of the lines they pin. threat_sites_test:69 (PROJECTILE), basis_from_direction_case:11,21 (_pose's basis pick), bmb_seams_case:144 ("._rest" allowance), flash_comfort_case:21 (a FlashGuard.spike line), mesh_primitive_owners_case:9 (changes), and baseline L16:281 and L20:532-533 (preload edges, unchanged).
- '\b_body_shape\b': 7. Hits are dispatcher.gd (74, 90, 99-103, 226), baseline:60 and a survey. tools/bot_gate_props.gd has '_body_shapes', an unrelated function. No hits in tests.
- '\b_deck_shape\b': 7 (dispatcher 75, 91, 106-110, 335; baseline:62). '\b_column_shapes\b': 6 (dispatcher 76, 115, 118, 119; baseline:61). No hits in tests for either.
- '\b_special_cues_checked\b': 5 (dispatcher 81, 137, 138; baseline:67). '_special_cues' in tests: only audio_cue_clip_pin_test.gd:100,192, which is that test's own function. special_cues.gd exists at the tip.
- '\b_warmed\b': 14. The 2 test hits are Threat.Painter._warmed in test_batch_reset_test.gd:204,320. No test reads Dispatcher._warmed.
- '\b_shared_graphs\b': 9, all inside activities.gd (193, 420-427) plus baseline and pool. Callers of 'shared_graph\b': audio.gd:4288, rib_cache_spots_test.gd:39,103 and shift_variants_test.gd:286.
- '[Gg]raph\w*\.reverse\(\)': 2, sockets.gd:273,478. Both run on a new graph copied from `base`. park_sockets_test.gd:53-57 checks that the input graph is preserved.
- Field writes on a ParkGraph ('(_graph|graph|g|_parameter_graph)\.(px|...|_hn)\s*=') happen only in park_graph.gd from_bytes (82-93) and sockets.gd on its own new graph. 'to_bytes\(\)|graph\.bin.*WRITE' in tests and tools: the only writer is tools/park_graph.gd:149, which tests point at user:// scratch (park_graph_test SCRATCH := "user://park_graph_test").
- 'Activities\._wall|activities\._wall': 0. The '._wall' hits in tests are other classes: the Cache device in device_props_asset_test, the deflector enemy, and the stage locks in w45_combat_formal_fixes_test. 'physics_material_override(\.\w+)?\s*=' in tests: every hit assigns a material the test made itself to the ball or a body, never Activities' wall.
- In the briefs (r46-c15, r49-v9, r50-b12, r51-d8, r51-w12, r51-k5, r51-t19), searched for dispatcher, dig_combat_test, mesh_primitive_owners, sketch-lint.baseline, activities.gd, test_batch_driver, palette_materials and enemy_boss_craft. No in-flight unit edits dispatcher.gd, mesh_primitive_owners_case.gd or activities.gd. V9 pins dispatcher.gd at 2 string reaches (the two '"_rest" in add' lines, 540 and 559), and B13 does not touch them. K5 explicitly leaves activities.gd alone. Every brief only shrinks baseline.json.
- Pushed branches: `git diff --stat merge-base..origin/entropy/c15-mind-deck-in-combat` over my files shows only baseline.json, with -4 lines in the L20 section (541-599). origin/entropy/v9-dead-fallbacks-and-string-reach touches none of my files. B12, D8, W12, K5 and T19 are not pushed.

**Parts.**
- **1. LEAD-301: delete the three unread caches and keep the grain warm-up with one direct call (one commit).** In sketches/core-loop/src/combat/dispatcher.gd:
- Delete the static vars `_mast_meshes` (77), `_pod_mesh` (78) and `_pod_mat` (79).
- Delete the functions `_get_pod_mesh()` (122-127), `_get_pod_mat()` (130-133), `_append_box()` (144-171) and `_get_mast_meshes()` (174-200), with their blank lines.
- In `warm_shared()`, delete `_get_mast_meshes(PERCH_HEIGHT)` and `_get_pod_mesh()`, and replace `_get_pod_mat()` with `PaletteMaterials.solid(Color.WHITE)`. That is the same call `_build_crew` makes on every spawn (`_material = PaletteMaterials.solid(_base_color)` at line 229, with `_base_color = Color.WHITE`).
- `warm_shared` keeps `_parts()`, the three shape getters and `_get_special_cues()`. No new interface: dispatcher.gd already calls `PaletteMaterials.solid`, warm_shared already discards return values, and no comment is added.

In the same commit:
- tests/unit/mesh_primitive_owners_case.gd: delete the DECLARED row `"src/combat/dispatcher.gd": ["_append_box"],`. The check compares exactly, so it fails without this. This is the named delete, not a loosening.
- scripts/sketch-lint.baseline.json: delete the three L14 lines `dispatcher.gd:_mast_meshes`, `:_pod_mat` and `:_pod_mesh` (63-65). The lint reports stale keys ('no longer offends: remove from baseline').
- tests/dig_combat_test.gd needs no edit. `Dispatcher.warm_shared()` still exists and its mast check (<= 4 children) is unchanged. Leave the stale comment above it whole; don't reword it.

Why nothing a player sees changes:
(a) Nothing reads the deleted caches. The greps print only their definitions and the warm_shared calls.
(b) The mast and pod meshes the game draws come from EnemyBossCraft's `_mesh_cache`, which this unit does not touch.
(c) `PaletteMaterials.solid` has one static side effect, building the grain textures in `surface_grain`. `solid(Color.WHITE)` and `solid(Palette.BRASS, 0.6)` both trigger it and leave the same shared state.

How the writer proves the warm-up still builds the grain: before and after the change, run a scratch Godot probe (HOME set to a scratch folder under artifacts/local) that calls `PaletteMaterials.reset_for_tests()`, then `Dispatcher.warm_shared()`, then prints `PaletteMaterials._grain_normal != null`, `_grain_rough != null` and `_grime != null`. All must print true both times. Keep the log under artifacts/local and paste it in the PR.

Alternatives weighed:
- Drop the grain call entirely. That saves one line but needs proof that the grain is already built before the first `drain_dig_burst` on every boot path. Rejected.
- Warm the drawn `EnemyBossCraft.dispatch_mast_assembly` and `dispatch_pod` instead. That adds new work to the first-frame budget, a timing change. Rejected; BakeWarm's standing of a sample enemy already builds them on stages that send a dispatcher.
- **2. LEAD-303: trace the surviving statics, record the verdict in the PR text, change no code.** No static needs a reset_for_tests line. Per static:

- `_body_shape` and `_deck_shape`: BoxShape3D resources, written once by their getters (99-110) with constant sizes and read by `_build_crew`:226 and `_build_mast`:335. No test or tool names them. A test cannot free a RefCounted resource by freeing nodes. No code changes their size. Safe to share.
- `_column_shapes`: maps `roundi(height*10)` to a BoxShape3D sized from that key (113-119), read by `_build_mast`:331. It grows only with distinct perch heights. No test hits. step5_enemy_boss_craft_test:268 counts the mast's CollisionShape3D nodes (2), not the cache. Safe.
- `_special_cues` and `_special_cues_checked`: `load("res://src/combat/special_cues.gd")`, which exists at the tip, read by `_voice`:418. ResourceLoader caches the same script anyway. No test swaps or reloads it. Safe.
- `_warmed`: set by the first `warm_shared` and never cleared, so in a batch every later file's `warm_shared` does nothing. What it skips is built on demand anyway. The model cache (`ModelFile.reset_for_tests`) and the grain (`PaletteMaterials.reset_for_tests`) are cleared per file by the driver and rebuilt on spawn by `_parts()` and `_build_crew`. The shapes and special cues persist. Skipping makes the first drain step only cheaper. The only tests near it (dig_combat_test 89-101, 355-368) set upper bounds on frame counts and children. Nothing reads `Dispatcher._warmed`. Safe.
- `Activities._shared_graphs`: only grows, through `shared_graph` and `_adopt_graph`. Its values are ParkGraph objects read from res://assets/park/<map>/graph.bin, which no test writes (they write under user://). No code writes fields of a shared graph (sockets.gd builds new ones, and park_sockets_test:57 proves the input is preserved). Its lazy members `_members`, `_hd` and `_hn` are deterministic. Sharing changes only how long a stage entry takes, which only falls; stage_entry_budget_test sets upper bounds. The identity check 'audio and activities share one graph per map' (stage_entry_budget_test:259) holds either way. Safe.
- `Activities._wall`: a PhysicsMaterial (friction 0, bounce 0.3) from `_wall_material` (1011-1016). It is already set to null in `Activities._exit_tree` when `_owns_shared` is set by `setup()`, and the driver frees tree.root's children between files. No test reads or edits it. Safe. L14 cannot see a reset in `_exit_tree`, the same kind of gap as LEAD-302.

The seven baseline lines stay: 60-62, 66-68, and activities 165-166. Adding resets only to shrink the list adds code that fixes no leak; this follows LEAD-283's precedent for `_parts`, `_find_wet` and `_interior_block`.

**Left, with reasons.**
- Leave tests/dig_combat_test.gd alone. The pool row says to update its `Dispatcher.warm_shared()` call, but under this plan the function stays and the call still compiles and passes. Its comment on line 363 goes stale ('2 meshes'); leave it whole and don't reword it. The explicit call there never does anything, because the combat drain at lines 89-101 and 358 already set `_warmed`. That is harmless; leave it.
- No reset_for_tests on Dispatcher or Activities, and no registration in tools/test_batch_driver.gd, for the reasons in part 2. The seven surviving L14 lines stay.
- Leave vista_megastructures.gd's own `_append_box`. It is a different function with a Transform3D signature, and its row in mesh_primitive_owners_case stays.
- Leave the survey pages (visuals-meshes.md, core.md, combat.md). They are kept as written, and core.md/combat.md are in scripts/ci/dated-records.json.
- Delete candidate, reported and not deleted: the `else: special_tell.emit("tell")` fallback in `_voice` (dispatcher.gd 421-422) is unreachable while special_cues.gd exists. The same pattern sits in foreman.gd and linker.gd. That is a separate lead.
- Observation, not this unit: `warm_shared` does not warm the mast and pod meshes the game draws (EnemyBossCraft `dispatch_mast_assembly` and `dispatch_pod`). BakeWarm's standing of a sample enemy covers them on stages that send a dispatcher. Changing that would be a timing change, not structure.

**Done looks like.** The unit is done when all of these hold:

1. dispatcher.gd no longer declares `_mast_meshes`, `_pod_mesh`, `_pod_mat`, `_get_mast_meshes`, `_get_pod_mesh`, `_get_pod_mat` or `_append_box`. Each of `git grep -n -P '\b(_mast_meshes|_get_mast_meshes|_pod_mesh|_get_pod_mesh|_pod_mat|_get_pod_mat)\b' -- sketches/core-loop scripts` prints nothing outside the excluded .glb files (no hit in src, tests, tools or scripts), and `_append_box` hits remain only in vista_megastructures.gd and the NAME regex of mesh_primitive_owners_case.
2. `warm_shared` calls `_parts()`, the three shape getters, `PaletteMaterials.solid(Color.WHITE)` and `_get_special_cues()`, in that order.
3. mesh_primitive_owners_case has no dispatcher row.
4. The baseline's L14 list has 3 fewer lines and nothing else changed in it.
5. The before/after probe log shows the three grain textures are built by `warm_shared` from a cleared PaletteMaterials.
6. The PR text carries the LEAD-303 trace for the seven surviving statics.
7. The checks are green: one plain `npm run sketch:fast -- --base origin/entropy/gate`, plus `npm run sketch:lint`, plus `npm test`, `node scripts/ci/format-changed.mjs --base origin/entropy/gate` and `npm run lint:js`, which apply because a file under scripts/ changed.

Pool after landing: LEAD-301 and LEAD-303 both landed.

**Focused tests.**
- unit_suite_test (runs tests/unit/mesh_primitive_owners_case.gd)
- dig_combat_test
- enemy_dispatcher_test
- enemy_dispatcher_flush_test
- step5_enemy_boss_craft_test
- anim_tell_fit_test
- pilot_live_craft_and_motion_test
- palette_materials_pin_test
- npm run sketch:lint (baseline stale-key and L14 check)
- Scratch Godot probe: before and after, PaletteMaterials.reset_for_tests(); Dispatcher.warm_shared(); print the three grain statics non-null

**Risks.**
- Shared file with every in-flight unit and with G39 (and possibly K6): scripts/sketch-lint.baseline.json. B13 changes only L14 lines 63-65. C15's pushed branch removes 4 lines in the L20 section (541-599), and G39 (LEAD-302) would touch at most spillway_scenery.gd:flow_scale at line 150 plus scripts/sketch-lint.mjs. The hunks are separate, so the merges are clean in any order; on a conflict, keep every removal. B13 can land before, after or alongside any of them. No other round candidate (K6, G38, T20) shares a file at the file level, as far as their lead rows name files.
- V9 pins dispatcher.gd at 2 private string reaches in tests/unit/world_reach_ins_case.gd. Both are '"_rest" in add' (lines 540 and 559), which B13 does not touch, so the count stays 2 whichever lands first. Rerun unit_suite_test after merging a newer tip.
- A reviewer may question the discarded `PaletteMaterials.solid(Color.WHITE)` call. Its reason goes in the PR text and the probe log, not a comment. If the Gate wants a pinned guard instead, the smallest one sets `Dispatcher._warmed = false` and calls `PaletteMaterials.reset_for_tests()` before `warm_shared`. That reaches two privates and resets a shared cache in the middle of a file, so I recommend the probe instead.
- sketch:fast picks tests that name dispatcher.gd (about 54 files name it). Run it once, in the background with a long wait, per the memory notes. prim_census is a slow bot test.

**Not settled.**
- I did not run Godot. Two points rest on reading. First, that `PaletteMaterials.solid` changes no shared state besides the grain: I read lines 216-229 and 417-438, and `brass_finish` sets only per-material fields. Second, that the warm-up has the same effect before and after. The writer's probe settles both.
- I did not check whether the grain warm-up in `warm_shared` is ever the first thing to build the grain in a real boot. Player, map and enemy code call `solid` 215 times, so it probably never is. Keeping the one call makes the question moot; dropping it would need that proof.
- The pool row asks to update 'the call in tests/dig_combat_test.gd'. I read that as needed only if `warm_shared` were removed or renamed, and it is not. If the Gate meant deleting that test's call, which never does anything (combat drained first), that is a separate test-only cleanup; I recommend leaving it.
- B12, D8, W12, K5 and T19 are not pushed, so their exact baseline hunks are unknown. Their briefs only shrink the lists, and none names dispatcher.gd, activities.gd or mesh_primitive_owners_case.gd.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- sketches/core-loop/src/world/director.gd:640 calls Activities.shared_graph through load("res://src/world/activities.gd").shared_graph(_graph_path) and keeps the result in _park_graph (cleared at 571). The scout's list of callers (audio.gd:4288, rib_cache_spots_test, shift_variants_test) leaves it out. It does not change the verdict. `git grep -n -P '\b\w+\.(px|py|pz|node_flags|...|_hn)\s*(\[[^\]]*\])?\s*[+\-*|&]?=(?!=)'` over src, tests and tools found no write to a graph field in director.gd. The only writes in src are sockets.gd, on new graphs (_overlay:261 uses Graph.from_bytes(base.to_bytes()), and the template at 412 uses Graph.new()). The test writes (park_park_dam_test:133, park_risk_sites_test:76, park_sockets_test:272/291-294, destructibles_world1_test:416-419) all act on graphs that the test reads itself with ParkGraph.read, from_bytes or sockets.template, never on the shared one.
- No missed caller or pin for the deleted code. I searched `\b(_mast_meshes|_get_mast_meshes|_pod_mesh|_get_pod_mesh|_pod_mat|_get_pod_mat|_append_box|warm_shared)\b` across the whole repo (excluding .glb). Hits: dispatcher.gd, combat.gd:1424, dig_combat_test:364, mesh_primitive_owners_case:9 (and its :14 row for vista_megastructures), baseline:63-65, and the survey pages core.md:97,102 and visuals-meshes.md:22,54,149. The quoted-string form `"(_mast_meshes|_pod_mesh|_pod_mat|_append_box|_get_\w+|warm_shared|_warmed)"` hits only mesh_primitive_owners_case:9,14. Reflection through Dispatcher.get/call/set or get_script_property_list on dispatcher: 0 hits. `BRASS, 0\.6|POD_RADIUS \* 3|PERCH_HEIGHT\)` hits only dispatcher.gd. A .md/.tla/.cfg/.tsv/.json search for the names finds only core.md, pool.tsv and the baseline. scripts/ci/dated-records.json does not name dispatcher. Pins checked and unaffected: the census pins (mesh_census.pin covers only the GLB parts and enemy_boss_craft dispatch_mast_assembly/dispatch_pod; prim_census_pin.tsv has no dispatch or pod row), the slice1 prim-token check (it scans survey_posts, bowl_approach, bay and activities, not dispatcher), the asset_rig_craft_audit scan (no pinned per-file count), L23 (src/core only), and the text pins in basis_from_direction_case, flash_comfort_case, bmb_seams_case and threat_sites_test (all on lines B13 does not touch).

**Claims in the scope that are wrong.**
- Part 1 says to hand-delete baseline lines 63-65. Every in-flight brief (C15, B12, D8, W12, K5, T19) carries the standing instruction for that file: never edit scripts/sketch-lint.baseline.json by hand; after every merge and before the last check, rewrite it with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that the branch only removes entries. The result should be the same three L14 lines, but the brief must say regenerate, not hand-edit.
- Part 2 lists only audio.gd and two tests as callers of shared_graph. director.gd:640 is a fourth, and it only reads (see missed_callers). The verdict that the graph is safe to share still holds.
- The claim that nothing observable changes needs one caveat in the PR text. warm_shared now does less work, so on the first frame combat.drain_dig_burst (combat.gd 1420-1428) is less likely to hit its budget early-return after warm_shared. RosterDig.tile_drain_step can therefore start in the same frame, and the dig warm-up can finish a frame sooner. That is a performance improvement, not a gameplay, signal or draw change. dig_combat_test's checks (lines 89-101 and 355-368) are upper bounds (< 30 frames, < 20 steps, <= 4 mast children), so they still pass. The writer should state this under hard limit 1 rather than claim no timing difference at all.

**Overlap with the unit in flight.**
- scripts/sketch-lint.baseline.json is shared with every in-flight unit, since each regenerates it, and with G39 if LEAD-302 changes L14. B13 removes only the L14 entries dispatcher.gd:_mast_meshes, :_pod_mat and :_pod_mesh (lines 63-65). C15's pushed branch (origin/entropy/c15-mind-deck-in-combat 47d82a0f1) removes 4 lines in L20. origin/entropy/v9-dead-fallbacks-and-string-reach touches none of B13's files. B12, D8, W12, K5 and T19 are not pushed. The hunks are apart, and regenerating with --write-baseline after each merge settles any conflict. B13 can land before or after any of them.
- src/combat/combat.gd belongs to C15. B13 does not edit it: warm_shared keeps its name and its one call at combat.gd:1424. The brief must forbid any edit there.
- V9 pins two private string reaches in dispatcher.gd ('"_rest" in add', lines 540 and 559) through tests/unit/world_reach_ins_case.gd. B13 does not touch those lines, and the count stays 2.
- K5 edits CraftPropMeshes.weathered_material's grain branch and tests/craft_materials_pin_test.gd. It does not change PaletteMaterials.solid or surface_grain, so B13's direct solid() call is unaffected.
- Round candidates: G39 (LEAD-171) edits tests/unit/basis_from_direction_case.gd, which text-pins dispatcher.gd's _pose basis pick (POD_LINES, REFERENCE_PICK_OWNERS). B13 does not touch _pose, so there is no file-level overlap with B13's owned files, but rerun unit_suite_test after either lands. G39 (LEAD-302) may change L14 in scripts/sketch-lint.mjs so that it follows resets made through a call. Neither Dispatcher nor Activities has a reset_for_tests, so that change cannot make B13's surviving entries stale. The only shared file is the baseline, so either order works; I would land B13 first because it is a pure delete and does not move with the lint. K6 (secrets.gd, weapon_driver, micro_mutations, fabricators, shop_counter, kinetic_sheet_capture), G38 (scripts/lib/cli.mjs and the flag scripts) and T20 (source_scan users; mesh_primitive_owners_case already uses SourceScan.captures) share no file with B13.

**The plan the check recommends.** The scout's plan is already the least-code version. I found no smaller one that is safe. Notes:
(1) Keeping the grain warm-up as one direct call is right. ModelFile.held (model_file.gd 36-49) applies no materials, so after the delete `PaletteMaterials.solid(...)` is the only thing in warm_shared that builds _grain_normal, _grain_rough and _grime. Dropping the call would need proof about the boot order; keeping it costs one line. `solid(Color.WHITE)` (the same call _build_crew makes at line 229) and `solid(Palette.BRASS, 0.6)` (the old call, unchanged) leave the same shared state. brass_finish and the emission settings touch only the material that gets thrown away (palette_materials.gd 216-237, 417-452). Either call is fine; keeping `Palette.BRASS, 0.6` makes the diff read most clearly as a pure delete.
(2) Other constants survive the delete: POD_RADIUS (631), MAST_WIDTH, DECK_SIZE and PERCH_HEIGHT stay in use, and Palette and PaletteMaterials stay used. The delete leaves no orphan constant.
(3) A smaller follow-up, not part of this unit: combat.gd:46, audio.gd and machine_fx.gd already preload special_cues.gd, and special_cues.gd preloads nothing. Dispatcher's _special_cues, _special_cues_checked and _get_special_cues could become a const preload, removing two more L14 lines and the dead `else: special_tell.emit("tell")`. The same lazy pattern is in foreman.gd, linker.gd and splitter.gd, so it is a separate lead across four files. List it as a delete candidate, as the scout did.
(4) LEAD-303 needs no code. Adding reset_for_tests to Dispatcher or Activities only to shorten the L14 list would add code that fixes no leak, which matches LEAD-283's precedent.

**What the brief must carry.**
- Never hand-edit scripts/sketch-lint.baseline.json. After the code change and after every merge of origin/entropy/gate, run `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`. Then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that the only change is the removal of the three L14 entries dispatcher.gd:_mast_meshes, :_pod_mat and :_pod_mesh.
- This is a delete unit (ruling es). Name exactly what is deleted: static vars _mast_meshes, _pod_mesh and _pod_mat; static funcs _get_pod_mesh, _get_pod_mat, _append_box and _get_mast_meshes in src/combat/dispatcher.gd; the warm_shared lines `_get_mast_meshes(PERCH_HEIGHT)` and `_get_pod_mesh()`; and the DECLARED row `"src/combat/dispatcher.gd": ["_append_box"],` in tests/unit/mesh_primitive_owners_case.gd, which compares exactly, so its removal is the named delete and not a loosening. `_get_pod_mat()` becomes one direct `PaletteMaterials.solid(...)` call in warm_shared. Add no comment.
- Do not edit src/combat/combat.gd (C15 owns it), tests/dig_combat_test.gd (its warm_shared call still compiles and passes; leave its stale comment whole), tools/test_batch_driver.gd, activities.gd, or the survey pages core.md and visuals-meshes.md (kept as written; core.md is a dated record).
- Probe for the grain warm-up, in the writer's own checkout after the import step. Use a SceneTree script under artifacts/local, run headless with HOME set to a scratch folder under artifacts/local. It preloads res://src/combat/dispatcher.gd and res://src/presentation/palette_materials.gd, calls PaletteMaterials.reset_for_tests(), then Dispatcher.warm_shared(), and prints whether _grain_normal, _grain_rough and _grime are non-null. Run it on the base and on the head; all three must print true both times. Keep the log under artifacts/local and paste it in the PR. Optional control: a run without the solid() line should print false, which shows the line is the only grain builder in warm_shared.
- PR text, under hard limit 1: say that warm_shared now does less work, so the first-frame dig warm-up can finish sooner (combat.gd 1420-1428), and that dig_combat_test's checks are upper bounds. No mesh, material, sound or signal the player meets changes: the drawn mast and pod come from EnemyBossCraft.dispatch_mast_assembly (line 341) and dispatch_pod (line 631), which this unit does not touch.
- PR text carries the LEAD-303 trace for the seven surviving statics (dispatcher _body_shape, _deck_shape, _column_shapes, _special_cues, _special_cues_checked and _warmed; activities _shared_graphs and _wall): who writes each one, that no test frees, edits or counts what it holds, and why it is safe to share. For _shared_graphs, name all four readers (activities.gd, audio.gd:4288, director.gd:640, the two tests) and the field-write grep result (no writes outside sockets.gd's own new graphs). For _wall, note it is cleared in Activities._exit_tree when setup() ran, a reset L14 cannot see. The Gate copies the verdict into LEAD-303's pool row when the unit lands. The writer does not edit pool.tsv.
- Delete candidate to report, not delete: the lazy special_cues load and its dead `else: special_tell.emit("tell")` in dispatcher._voice (lines 418-422). The same pattern is in foreman.gd, linker.gd and splitter.gd, and combat.gd:46 already preloads special_cues.gd.
- Checks: one plain `npm run sketch:fast -- --base origin/entropy/gate`, started in the background with a long wait, since about 54 tests name dispatcher.gd. Then one extra call with --base, --base-check and a --test for each test the plain call did not pick, from: unit_suite_test, dig_combat_test, enemy_dispatcher_test, enemy_dispatcher_flush_test, step5_enemy_boss_craft_test, anim_tell_fit_test, pilot_live_craft_and_motion_test, palette_materials_pin_test and every_script_compiles_test. Then `npm run sketch:lint`, `npm test`, `node scripts/ci/format-changed.mjs --base origin/entropy/gate` and `npm run lint:js`, because the baseline under scripts/ changed. Known reds that are not this unit's: tests/slice1_patch_and_w1_craft_test.gd and tests/stage_modifier_test.gd (see KNOWN-FAILING.tsv).
