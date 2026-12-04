# Scope of unit K5, round 51

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** K5: a parameter no caller sets (LEAD-295) and the effect owner's private reaches from tools/fx_capture.gd (LEAD-59). LEAD-114 is left, with the reason given below.

**Why.** LEAD-295 is confirmed. `CraftPropMeshes.weathered_material(color, roughness, metallic, emission_energy, tag, use_plate := true, tile_m := 3.2)` in sketches/core-loop/src/presentation/craft_prop_meshes.gd (line 21) has 35 call sites in src and 14 in tests. Only one passes `false`: the pin row `weathered_no_plate` at line 109 of tests/craft_materials_pin_test.gd. Every other call passes `true` or leaves it at the default. So the `else: PaletteMaterials.surface_grain(mat)` branch (line 33) runs only for that pin. Fourteen src calls write `true` only to reach `tile_m`. `surface_grain` keeps 24 other callers, so it stays.

LEAD-59 is confirmed and has grown. tools/fx_capture.gd makes 20 private reaches: 9 to `vfx._bursts`, 3 to `vfx._fx`, 2 to `vfx._glyphs`, and 1 each to `vfx._draw_glyph`, `vfx._build_bursts`, `vfx._build_glyphs`, `vfx._build_fx`, `vfx.kill_mark._slots` and `kill_mark._draw`. The tool quits under headless, so no test runs it. In `_burst_shot` and `_moment_shot` the `vfx` parameter is untyped, so the every-script-compiles check cannot see those reaches. A rename in vfx.gd would break the stills tool without any check noticing. The same `_build_glyphs/_build_bursts/_build_fx` trio is also reached by tests/kill_look_test.gd (lines 32-34) and tests/combat_juice_elevation_test.gd (lines 40-42), so one public build call serves three callers.

LEAD-114 is real, but folding it changes which frame the workshop and pause menu build on during the title's first frames, so it is left (see `leave`).

File-level overlap: none with the eight in-flight units. I checked every brief and the diffs of the five pushed branches (c15, c16, g36, t17, v9) against 907000eae. The only hit was C15 editing sketches/core-loop/ARCHITECTURE.md, which this plan does not touch. Of K5's files, the briefs mention only craft_prop_meshes.gd, craft_materials_pin_test.gd and stake_devices.gd: under V8 and S10, which have landed (merges 549fe8333 and 44563341b), and under T18, which explicitly leaves craft_materials_pin_test.gd alone. No overlap with D8, W12, G37 or T19 either: none of their leads names these files, and kill_look_test.gd, combat_juice_elevation_test.gd and fx_capture.gd do not reach `_pulse_clock` or `_charging`. K5 can land in any order relative to them.

**Files it would change.**
- sketches/core-loop/src/presentation/craft_prop_meshes.gd
- sketches/core-loop/src/boss/arena.gd
- sketches/core-loop/src/world/contraptions.gd
- sketches/core-loop/src/world/stake_devices.gd
- sketches/core-loop/src/world/survey_posts.gd
- sketches/core-loop/tests/craft_materials_pin_test.gd
- sketches/core-loop/src/presentation/vfx.gd
- sketches/core-loop/src/presentation/kill_mark.gd
- sketches/core-loop/tools/fx_capture.gd
- sketches/core-loop/tests/kill_look_test.gd
- sketches/core-loop/tests/combat_juice_elevation_test.gd

**Searches it ran.**
- git grep -n -P 'weathered_material' 907000eae -- sketches/core-loop: 1 definition and 35 src calls (arena 5, activities 15, bowl_approach 2, contraptions 10, hero_assets 2, radio_cache 1, rescue_site 1, stake_devices 6, survey_posts 2), plus tests (craft_materials_pin_test 13, greybox_eradication_test 1). None in tools, scenes or data.
- git grep -n -P 'use_plate' 907000eae -- sketches/core-loop: 3 lines, all in craft_prop_meshes.gd (lines 21, 22, 30). Outside the sketch, only pool.tsv and structure-sweep/visuals-meshes.md mention it, and visuals-meshes.md is frozen in dated-records.json.
- Calls that pass a 6th argument: 14 src calls pass `true, <tile>` (arena.gd lines 411, 441, 449, 486; contraptions.gd lines 1145, 1152; stake_devices.gd lines 264, 266, 269, 270, 274, 276; survey_posts.gd lines 230, 237). In the pin test, 7 rows pass `true, <tile>` (lines 97-103) and 1 passes `false` (line 109, pin key `weathered_no_plate` at line 38). The `, true)` at activities.gd line 1087 belongs to the outer call.
- git grep -n -P 'surface_grain' 907000eae -- sketches/core-loop: 24 callers besides craft_prop_meshes.gd line 33, so it stays.
- git grep -n -P '_mat_cache|"mat:' in craft_prop_meshes.gd: the key is read only inside the file. The other `mat:` key (`mat:furnace_smoke_plume`) cannot collide with the shorter key.
- git show 907000eae:sketches/core-loop/tools/fx_capture.gd | grep -o -P '(vfx|kill_mark)\._\w+' | sort | uniq -c: 20 reaches (_bursts 9, _fx 3, _glyphs 2, _build_bursts/_build_glyphs/_build_fx/_draw_glyph 1 each, kill_mark._slots 1, kill_mark._draw 1)
- git grep -n -P '_build_(glyphs|bursts|fx)\(' 907000eae -- sketches/core-loop: vfx.gd setup (lines 116, 122, 123), tests/combat_juice_elevation_test.gd (40-42), tests/kill_look_test.gd (32-34), tools/fx_capture.gd (126, 133, 134)
- git grep -c -P '\._(fx|bursts|glyphs)\b' in tests and tools: 11 files. Most are read-only assertions on glyph slots and are out of scope.
- git grep -n -P 'fx_capture' across the sketch: only docs and one comment in kill_look_test.gd. No test runs the tool, and it quits(2) when AppShell.headless().
- git grep -n -P 'fixed_seed' in fx_library.gd and vfx.gd: GPU pools use a fixed seed (fx_library.gd lines 444-445). The CPU bursts built in vfx._build_bursts do not.
- tests/unit/mesh_fx_owners_case.gd: vfx.gd must not declare `step` or `publish` (DENSITY_MOVED). The new names must avoid both.
- git grep -n -P '_menu_script|_step_menu_modules_later|MetRecord|menu_modules' 907000eae: game.gd lines 63-70, 391-459 and 468; ARCHITECTURE.md line 11 describes four steps; tests/menu_modules_lazy_test.gd checks frames >= 6 and has_meta('met_watch').
- git grep -c -P -i 'menu|warm|met_watch|MetRecord|workshop|camp_hub|enemy_spawned' over models/*.tla: EarnedSave 7, RunFlow 4, YardLock 1. Every hit is the pause menu's Restart or Quit. No model names menu_modules, _step_menu_modules_later, met_watch or MetRecord.
- In-flight overlap: every brief grepped for these files and ARCHITECTURE.md; git diff --name-only 907000eae...origin/entropy/{c15,c16,g36,t17,v9} on these files hit only ARCHITECTURE.md (C15). T18 leaves craft_materials_pin_test.gd alone. K4, T18 and B12 are not pushed yet.

**Parts.**
- **1. LEAD-295: delete weathered_material's use_plate parameter (a named delete under ruling es).** In sketches/core-loop/src/presentation/craft_prop_meshes.gd `weathered_material`: delete `use_plate := true` from the signature, `str(use_plate)` and its `:%s` from the cache key, and the `if use_plate: ... else: PaletteMaterials.surface_grain(mat)` choice, keeping the single call `weather_existing_material(mat, tile_m)`. In the same commit, remove the `true, ` argument before the tile from the 14 src calls (arena.gd lines 411, 441, 449, 486; contraptions.gd lines 1145, 1152; stake_devices.gd lines 264, 266, 269, 270, 274, 276; survey_posts.gd lines 230, 237) and from the 7 pin rows at lines 97-103 of tests/craft_materials_pin_test.gd. Their expected hashes do not change, because every live call already took the plate branch. The brief must name the deletion of the `weathered_no_plate` row (line 38 in PINS and line 109 in the builder), because its only subject is the deleted branch. A missed caller fails to compile (bool for a float parameter, or too many arguments). No mesh, material, sound or save changes. The cache key is private to the file.
- **2. LEAD-59 part a: one public build call on Vfx.** Add `func build_effects() -> void: _build_glyphs(); _build_bursts(); _build_fx()` to src/presentation/vfx.gd, with the writer free to choose the name. Move its three callers to it in one commit: the `_vfx()` helper in tests/kill_look_test.gd, `_make_vfx()` in tests/combat_juice_elevation_test.gd, and tools/fx_capture.gd `_run`. The tool would then build glyphs and pools before the burst shots instead of after. Those extra nodes are idle and hidden, so the burst stills should not change. `setup()` keeps its own interleaved calls: reordering root's children there (hero_fx and sparkles sit between glyphs and bursts) is not this unit's job.
- **3. LEAD-59 part b: freeze and release live effects through the owner.** Add three public calls on Vfx: `preroll(fraction)` sets preprocess = lifetime * fraction on every node in `_fx.values()` and `_bursts`; `hold(fraction)` sets t = fraction on live glyphs and calls `_draw_glyph`, calls `kill_mark.hold(fraction)` and `kill_mark.set_process(false)`, and sets speed_scale to 0 on every pool node; `release()` calls `kill_mark.clear()` and `kill_mark.set_process(true)`, sets t = 1 on every glyph and hides it, and sets emitting = false and speed_scale = 1 on every pool node. Add `func hold(t: float)` to src/presentation/kill_mark.gd, which sets t and calls `_draw` on live slots. Rewrite tools/fx_capture.gd `_burst_shot` and `_moment_shot` as preroll, fire, one frame, hold, save, release, timer. That leaves no underscore reach and lets both take `vfx: Vfx` typed, so the compile check sees them. Applying preroll, hold and release to every pool in a burst shot is equivalent to the per-kind loops it replaces, because the other pools are idle. Before refactoring, pin the new calls in tests/kill_look_test.gd: after `kill_look`, `hold(0.35)` leaves every live glyph and mark slot at t 0.35, every pool node at speed_scale 0 and the mark not processing; `release()` hides them and restores emitting false, speed 1 and processing; `preroll` sets each node's preprocess to its lifetime times the fraction. `vfx.camera = Eye` and `vfx.root` stay, since both are public fields.

**Left, with reasons.**
- LEAD-114, whole. Folding `MetRecord.watch` into step 0 would remove the empty `MENU_PATHS[1]` and the special cases in `_menu_script` (line 422) and `_step_menu_modules_later` (line 448), saving about 6 lines. But in a played game it builds the workshop and pause menu one MENU_MODULES_FRAMES_APART wait (2 frames, of about 11 now) sooner, and it puts the watch on the camp hub's frame. That changes what runs on the menu's first frames, so by the rule in this task it is left. The hub, watch, workshop and pause order would stay the same, and nothing a player saves would change: the watch only connects enemy_spawned, and no title-time enemy is affected because the order stays. The warm-up is in no formal model. menu_modules_lazy_test (frames >= 6) would still pass, so no test would catch the timing shift. The pool row itself asks for a frame-time reading before and after on hardware. ARCHITECTURE.md line 11, which describes the four steps, is also being edited by C15.
- The other private reaches into vfx and kill_mark from tests: kill_mark._slots in combat_juice_elevation_test (6) and kill_look_test (4), and vfx._glyphs in player_fx_test, status_marks_test, why_callout_test, windup_rows_test, rivet_kit_test, pack_pressure_test and tools/stress_capture.gd. They are read-only assertions or fixtures on internals, not LEAD-59's subject, and W12 is moving through stress_capture.gd. List them as a follow-up lead.
- Changing vfx.setup() to call build_effects(): it would reorder root's children (hero_fx and sparkles after the pools), which risks draw-order ties for no gain.

**Done looks like.** The unit is done when:
- `git grep -n -P 'use_plate'` over sketches/core-loop prints nothing, and `weathered_material` has one signature with `tile_m` sixth.
- craft_materials_pin_test passes with every remaining expected hash unchanged; only the `weathered_no_plate` row is gone, as the brief names.
- `git show HEAD:sketches/core-loop/tools/fx_capture.gd | grep -c -P '(vfx|kill_mark)\._\w+'` prints 0, and no test or tool calls `_build_glyphs`, `_build_bursts` or `_build_fx` (only vfx.gd setup and build_effects do).
- kill_look_test pins preroll, hold and release, and passes both before the fx_capture rewrite (against the new calls) and after.
- combat_juice_elevation_test and kill_look_test pass unchanged apart from calling build_effects.
- mesh_fx_owners_case still passes (no `step` or `publish` declared in vfx.gd).
- One plain `npm run sketch:fast -- --base origin/entropy/gate` and `npm run sketch:lint` are green.
- The pull request names the deleted parameter, branch and pin row, gives the reason LEAD-114 was left, and lists the remaining test reaches as a follow-up lead.

**Focused tests.**
- sketches/core-loop/tests/craft_materials_pin_test.gd
- sketches/core-loop/tests/greybox_eradication_test.gd
- sketches/core-loop/tests/kill_look_test.gd
- sketches/core-loop/tests/combat_juice_elevation_test.gd
- sketches/core-loop/tests/unit/mesh_fx_owners_case.gd (through its unit runner)
- the every-script-compiles check (tests/support/every_script_compiles_child.gd), which shows no missed weathered_material caller and the typed fx_capture parameters
- tests that name arena.gd, contraptions.gd, stake_devices.gd, survey_posts.gd or vfx.gd, as picked by the one plain sketch:fast call

**Risks.**
- Under the brief template's 'no test deleted or weakened' rule, deleting the `weathered_no_plate` pin row could be read as weakening a test. The brief must name it as a ruling-es delete, because the row's only subject is the deleted branch.
- fx_capture.gd has no test, and its CPU burst particles are not seeded, so before and after stills of burst_* and moment_* are not byte-stable. Only the spec_* frames are byte-stable, and they are untouched. The kill_look_test pin of preroll, hold and release is the real guard. An optional windowed run on the Mac (HOME set to a scratch folder) comparing drawn_px and contrast against two base runs is the only pixel evidence.
- Building glyphs and GPU pools before the burst shots in fx_capture adds idle, hidden nodes to those stills. They should draw nothing (GPU pools start with emitting off), but the writer should confirm that FxLibrary.build leaves emitting false.
- Adding about 35 lines to vfx.gd and 5 to kill_mark.gd that only a tool and tests call goes against 'no layer that only one caller needs'. The justification is project rule 7: the owner holds the state, and a caller gets one small call instead of 20 untyped reaches the compile check cannot see. If the coordinator weighs it the other way, ship part 1 and part 2 alone and leave part 3 with that reason.

**Not settled.**
- I did not run fx_capture or Godot, so whether the burst stills are pixel-identical once the idle glyph and GPU pools exist during the burst shots is argued from reading, not measured.
- Whether a delegated writer on the Mac Studio can open a windowed Godot for an fx_capture before/after run: no display was checked.
- For LEAD-114, I estimated the frame counts by reading `_step_menu_modules_later` (about 11 frames now, about 9 after a fold, plus thread-load polls). I did not measure them.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- The scope says weathered_material has "35 call sites in src". Its own per-file counts add up to 44, and so does `git grep -o -P 'weathered_material\(' 907000eae -- sketches/core-loop/src` (45 hits minus the definition): arena 5, activities 15, bowl_approach 2, contraptions 10, hero_assets 2, radio_cache 1, rescue_site 1, stake_devices 6, survey_posts 2. The plan is not affected. The 14 calls that pass `true, <tile>` are correct. No call spans lines (a balanced-paren grep printed 0). None passes `false` or a variable.
- The part 2 risk note covers only the burst stills. build_effects() also changes the order of vfx.root's children during the moment shots. Today the order is bursts, then glyphs and kill_mark, then GPU pools. Afterwards it is glyphs and kill_mark, then bursts, then GPU pools, the same relative order as Vfx.setup() in the game. The glyph and kill-mark materials have their own render priorities, so tree order should not decide the draw order. Still, the brief should say that moment_* stills are covered by this argument, not by a measurement.
- Minor: the pool row for LEAD-59 names `src/dev/fx_capture.gd`. The file is `sketches/core-loop/tools/fx_capture.gd`. The scope uses the right path, but the brief should name only the tools/ path.

**Overlap with the unit in flight.**
- None at the file level. I diffed the five pushed branches against 907000eae with `git diff --name-only`: origin/entropy/c15-mind-deck-in-combat, c16-memo-cores-and-flow-drawer, g36-cli-dash-value, t17-stand-ins-and-scenery-reset and v9-dead-fallbacks-and-string-reach. None touches vfx.gd, kill_mark.gd, fx_capture.gd, kill_look_test.gd, combat_juice_elevation_test.gd, craft_prop_meshes.gd, arena.gd, contraptions.gd, stake_devices.gd, survey_posts.gd, craft_materials_pin_test.gd, greybox_eradication_test.gd or mesh_fx_owners_case.gd. C15 and T17 both edit scripts/sketch-lint.baseline.json, which K5 does not need: K5 adds and removes no preload, so the L16 and L20 lines do not move.
- K4, T18 and B12 are not pushed. Their briefs name none of K5's files. T18 explicitly leaves the Recorder in tests/craft_materials_pin_test.gd alone, and its eleven hand-read tests do not include kill_look_test or combat_juice_elevation_test. K4 and B12 name every_script_compiles_test only as a check to run.
- The other candidates of this round: G37 (LEAD-186) is about what every_script_compiles cannot see through an untyped value, which is exactly the fx_capture gap, but it edits the compile check and K5 does not. W12 (LEAD-298) touches tools/bot_driver.gd, perf_bench.gd, stress_capture.gd and the Warden tests. D8 is docs only, and T19 touches other tests. K5 shares no file with them and can land in any order.

**The plan the check recommends.** Keep the scope's three parts. Change only the fallback. If the coordinator decides that part 3 (preroll, hold and release on Vfx, plus hold on KillMark) adds API that only one tool needs, the fallback should not just ship parts 1 and 2 and leave the rest. It should also type `_burst_shot(vfx: Vfx, ...)` and `_moment_shot(vfx: Vfx, ...)` in tools/fx_capture.gd. That is a two-token change. The compile check (tests/every_script_compiles_test.gd scans res://tools) would then see all 20 reaches, which closes the "a rename breaks the stills silently" risk at almost no cost. There is precedent for doing part 3 in full: src/presentation/dig_fx.gd already has a public `freeze_rupture(seconds)`, an owner-side freeze for stills. Its callers are tools/look_harness.gd (lines 813, 825), tests/dig_fx_test.gd and tests/fxd_side_read_test.gd. The writer could name the new calls after it (for example `freeze_still(fraction)` and `thaw()`) instead of the generic `hold` and `release`, which already exist on enemy_gait, melody_lease and arena_mind_dress. Do not reuse `vfx.clear()` as the release. It does not stop the GPU pools or restore speed_scale, and it resets the global Density.live() and the pops.

**What the brief must carry.**
- Part 1 named deletes under ruling es: the `use_plate` parameter, its `else: PaletteMaterials.surface_grain(mat)` branch, and the `weathered_no_plate` pin, both its PINS key (line 38) and its case (line 109) in tests/craft_materials_pin_test.gd. Say why no coverage is lost: tests/palette_materials_pin_test.gd still pins `surface_grain` directly (lines 57 and 133-134), and 24 other src files still call it.
- Keep `const PaletteMaterials` in craft_prop_meshes.gd. It is still used at lines 742, 1175 and 1177.
- Correct the count: there are 44 src calls to weathered_material, not 35. Edit only the 14 that pass `true, <tile>`: arena.gd lines 411, 441, 449, 486; contraptions.gd lines 1145, 1152; stake_devices.gd lines 264, 266, 269, 270, 274, 276; survey_posts.gd lines 230, 237. Also edit pin rows 97-103. Leave activities.gd line 1087 alone: its `, true)` belongs to the outer call.
- Part 2: vfx.setup() keeps its own interleaved build calls. build_effects() changes the child order only in the two tests and the tool, and in the moment shots that order now matches setup()'s.
- Part 3: pin preroll, hold and release in tests/kill_look_test.gd first, against the unchanged fx_capture, then rewrite the tool. New names must avoid `step` and `publish` (tests/unit/mesh_fx_owners_case.gd DENSITY_MOVED). Add no comment. Leave the existing line-7 comment in kill_look_test.gd as it is.
- Fallback if part 3 is dropped: still type the `vfx` parameter of `_burst_shot` and `_moment_shot` as `Vfx`, so every_script_compiles covers the reaches. List the remaining reaches as a follow-up lead.
- Leave the other read-only reaches to a follow-up lead: kill_look_test lines 43-44, 62, 69, 74-75, 83 and 93; combat_juice_elevation_test's kill_mark._slots; player_fx_test, status_marks_test, why_callout_test, windup_rows_test, rivet_kit_test and pack_pressure_test (line 505 writes vfx._glyphs); and tools/stress_capture.gd line 536, which W12 also touches.
- Unsettled, and must be said in the pull request: whether the burst_* and moment_* stills are pixel-equal is argued from reading, not measured. The CPU bursts are not seeded, so a before-and-after sha256 comparison of those stills cannot prove anything. The kill_look_test pin is the guard.
- LEAD-114 stays left, for the reason the scope gives: folding it shifts when the workshop and pause menu build during the title's first frames. No test, tool or model outside game.gd reads MENU_PATHS, MENU_STEPS or the 'menu_modules step' boot lines. Only CONTRACTS.md lines 728 and 739 describe them in prose.
