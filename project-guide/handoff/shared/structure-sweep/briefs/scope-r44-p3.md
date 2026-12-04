# Scope of unit P3, round 44

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** P3 (LEAD-143): scripts in the lower layers stop loading src/presentation/palette_materials.gd

**Why.** P3 is not worth running this round, and LEAD-143 should not be planned as a unit of its own. None of options (a), (b) or (c) gives a fix that both leaves little code and is honest.

What the code shows at tip 554102e28:
- 52 scripts in the lower layers preload the factory, all with the same line, `const PaletteMaterials := preload("res://src/presentation/palette_materials.gd")`. They are movement 1, build 7, combat 11, boss 7 and world 26. That count matches the row.
- 45 more lower-layer scripts use `PaletteMaterials.` through a constant they inherit without loading the file. Examples are the enemy.gd subclasses such as lamp_swarm.gd, the device.gd and stage_map.gd subclasses, and waking.gd through stub_boss.gd. So 96 files call the factory at 310 call sites: solid 204, unshaded 53, striped 13, surface_grain 12, water 7, look_texture 4, ground_material 4, painted_texture 3, slot_material 2, and one each for workshop_sky_later, warm_look, settle_sky_on_exit, hazard_stripe, drop_checkers, checker_texture, ball_material and SLOT_TABLE.
- The L20 list holds 254 entries. 52 of them are `X -> palette_materials.gd`. Two more are world -> material_slots.gd, from park_recipes.gd and park_terrain.gd.
- The factory uses only engine resources and its own static caches. It depends on core/palette.gd (colours, layer 1) and on presentation/material_slots.gd (a pure table that loads no .gd file). By path it also loads time_sky.gdshader, assets/textures/*.webp and the shader and .tres files of the slot table. It uses WorkerThreadPool for the sky and holds 17 static caches, which `reset_for_tests()` clears. tools/test_batch_driver.gd preloads it (line 42) and calls that reset (line 226).

(a) Move the factory down:
- Into core: L23 fails. The file names ImageTexture and builds StandardMaterial3D, ShaderMaterial and PanoramaSkyMaterial with `.new()`, and L23 says "never list the file". It would also undo unit C7 (CORE-03), which moved this factory out of core on purpose.
- Into movement: it would clear 54 L20 entries, but the ADR says layer 2 is the ball, so a material and sky factory there is wrong. material_slots.gd would have to move with it.
- Into a new layer under movement: that adds a layer, changes TADR-014's table and LAYERS together, and lets the stage and the boss load drawing code freely. TADR-014 rejected the 223-pair order for exactly that reason (LEAD-123).
- Each variant edits 131 files that name the path, 23 that name the material_slots path, 7 registry.json rows and 6 registry.d files.

(b) Hand callers their materials: this means adding plumbing to 96 files and 310 call sites. Many are static builders with no context object (model_kit.gd, stage_map.gd, enemy_casting.gd, tier_mark.gd, consumables.gd). It adds parameters that only one caller needs, which the writer rules forbid. Passing the script itself in, as `beacon.setup(PaletteMaterials, ...)` does today, only hides the load. C14 (PR 1436) removes that very pattern.

The fix that works is the one TADR-014 and C14 already use: split a module's view into src/presentation, as C14 does with beacon.gd and beacon_look.gd. The 52 entries then leave one module at a time, inside the units that own those modules. Moving whole files up does not help either. Only 1 of the 52 (world/sluice_valves.gd) has no loader in a lower layer, so moving any other file up just turns its loaders' loads into new upward pairs.

The Gate can record this verdict on the LEAD-143 row instead of running a unit.

**Files it would change.**
- (none)

**Searches it ran.**
- git grep -n -P 'palette_materials' 554102e28 -- sketches/core-loop/src sketches/core-loop/tools sketches/core-loop/tests | wc -l -> 120 lines
- git grep -l -P 'palette_materials' 554102e28 -- sketches/core-loop/src, grouped by folder -> boss 7, build 7, combat 11, movement 1, world 26, presentation 26, ui 2, game.gd 1
- git grep -n -P 'palette_materials' 554102e28 -- src/{movement,combat,build,world,boss} -> 52 lines, all `const PaletteMaterials := preload("res://src/presentation/palette_materials.gd")`
- git grep -h -o -P 'PaletteMaterials\.\w+' 554102e28 -- src/{movement,combat,build,world,boss} | sort | uniq -c -> 310 call sites: solid 204, unshaded 53, striped 13, surface_grain 12, water 7, look_texture 4, ground_material 4, painted_texture 3, slot_material 2, one each for 8 others
- git grep -l -P 'PaletteMaterials\.' (lower layers) compared with git grep -l -P 'palette_materials\.gd' -> 96 files use it, 45 of them through an inherited constant without loading it; boss/stub_boss.gd loads it only for its subclass waking.gd
- git grep -h -o -P 'PaletteMaterials\.\w+' 554102e28 -- src/presentation src/ui src/game.gd src/boot src/dev | wc -l -> 72
- node on a scratch copy of scripts/sketch-lint.baseline.json: L20 has 254 entries, 52 of them `-> palette_materials.gd` and 2 `-> material_slots.gd` (world/park/park_recipes.gd, world/park/park_terrain.gd); L16 and L14 name neither file
- node with buildScriptGraph from scripts/sketch-lint.mjs on a scratch copy: for each of the 52 loaders, its loaders by layer -> 51 have a loader in a lower layer; only world/sluice_valves.gd has none
- git grep -n -P 'SCREEN_CLASSES|BUILT_SCREEN_CLASSES|const LAYERS|L23|L20' 554102e28 -- scripts/sketch-lint.mjs -> L23 checks src/core only and forbids ImageTexture and *Mesh, plus StandardMaterial3D/ShaderMaterial/*SkyMaterial built with .new()
- git grep -l -P 'presentation/palette_materials' 554102e28 | wc -l -> 131 files; registry.json 6 rows and 6 registry.d files name it
- git grep -l -P 'presentation/material_slots' 554102e28 | wc -l -> 23 files
- git grep -n -P 'PaletteMaterials|palette_materials|LampSwarm|_painted' 554102e28 -- sketches/core-loop/tools/test_batch_driver.gd -> preload on line 42, PaletteMaterials.reset_for_tests() on line 226; no reset for LampSwarm._painted
- git show 554102e28:scripts/ci/dated-records.json | grep -c 'adr/' -> 0 (TADR-014 is not a dated record)
- git diff 554102e28 608429114 (C14) -- src baseline -> core/beacon.gd drops its palette_materials preload and the beacon.setup(PaletteMaterials, ...) hand-in; the new presentation/beacon_look.gd preloads palette_materials
- git diff 554102e28 090ae4091 (S9) -- src -> no palette_materials lines changed; it touches world/activities.gd and world/destructibles.gd, two of the 52

**Parts.**
- **Move the factory down (option a).** Leave it. Moving it into core fails L23 and undoes C7 (CORE-03). Moving it into movement (layer 2, the ball) puts a factory where the ADR says the ball lives, and material_slots.gd would have to go too. A new layer under movement changes TADR-014 and LAYERS and lets lower layers draw freely, which TADR-014 rejected (LEAD-123). It would clear 54 L20 entries but needs path edits in 131 + 23 files, 7 registry.json rows and 6 registry.d files. The batch driver's statics do not change (only the preload path on line 42).
- **Hand callers their materials (option b).** Leave it. 96 files and 310 call sites, many of them static builders with no context object. It adds parameters that only one caller needs, which the writer rules forbid. Passing the script object in, as `beacon.setup(PaletteMaterials, ...)` does today, only hides the load, and C14 removes that pattern.
- **LEAD-143 row (Gate records edit, not a writer unit).** Record the verdict: 52 loaders, plus 45 files that use it through an inherited constant (96 files, 310 call sites). The entries leave per module, when each module's view splits into src/presentation (the C14 pattern), inside the units that own those modules. Nothing here edits a dated record.

**Left, with reasons.**
- sketches/core-loop/src/presentation/palette_materials.gd and material_slots.gd stay where they are
- All 52 `-> palette_materials.gd` and 2 `-> material_slots.gd` L20 entries stay until each owning module's view split
- LEAD-241 (LampSwarm._painted built from PaletteMaterials.solid, which reads _grain_normal) is unchanged by this verdict; it stays with T14
- tools/test_batch_driver.gd: no change

**Done looks like.** No writer unit. Done means the Gate's LEAD-143 row says the fix is a per-module view split and gives the true count: 52 loaders plus 45 inherited users, 310 call sites. File overlap with the other candidates and with the units in flight is none, because P3 writes no file. If the Gate overrode this and moved the factory anyway, it would share test_batch_driver.gd (line 42) and the LampSwarm context with T14, the live pages that cite the path with D6, world/activities.gd and world/destructibles.gd with S9, and game.gd, hero_assets.gd and the new beacon_look.gd with C14. In that case S9, C14 and T14 should land first.

**Focused tests.**
- (none)

**Risks.**
- The L20 list keeps 54 factory-related entries for a long time; the count drops only as view splits land
- 45 inherited users (enemy.gd, device.gd, stage_map.gd and stub_boss.gd subclasses) are invisible to L20; a view split of enemy.gd must carry its subclasses' calls too, or that file's entry cannot leave

**Not settled.**
- I did not read the B9 head (no commit was given). It touches tools/bot_driver.gd and tests/bot_*, which do not name palette_materials at this tip, so no overlap is expected
- Whether Andrew would accept a separate drawing layer under movement is a TADR-014 change only he or the Gate can rule on; I judged it against the ADR's stated reason for rejecting the 223-pair order
- I did not run Godot; nothing here needed it

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Small error in a search line: it says C14's core/beacon.gd 'drops its palette_materials preload'. At tip 554102e28, core/beacon.gd never names palette_materials or PaletteMaterials (`git grep -n 'palette_materials\|PaletteMaterials' -- src/core/beacon.gd` prints 0 lines). The factory reaches beacon through `beacon.setup(PaletteMaterials, MaterialSlots, RecipeProps, Dispatcher, RosterDig)` at src/game.gd:212, tests/lantern_beacon_clearance_test.gd:74 and tests/recipe_props_test.gd:103. At C14's head 608429114, only presentation/beacon_look.gd:5 preloads it, and no setup(PaletteMaterials, ...) is left. The verdict still holds.
- The registry counts disagree with each other: one place says '7 registry.json rows' and another says '6 rows'. The true numbers are 6 rows in assets/registry.json and 6 files in assets/registry.d, 12 entries in all, each `loader: src/presentation/palette_materials.gd:look_texture (format string textures/%s.webp)`. That gives 7 asset files under the 131 path-naming files, not 13.
- Not an error in P3's verdict, but the LEAD-143 row the Gate would edit is out of date. It still says six registry.json rows name a line of src/core/palette.gd and are wrong now. `git grep -c 'src/core/palette.gd' -- assets/registry.json` prints 0, so unit R3 already fixed that clause and it should be dropped.

**Overlap with the unit in flight.**
- None at the file level, because P3 writes no file. C14 (PR 1436) adds a 53rd preloader of the factory, presentation/beacon_look.gd. It is presentation to presentation, so it adds no L20 entry, and C14's baseline diff changes no `-> palette_materials.gd` L20 line. It removes core/beacon.gd from L23 and its L16 keys. S9 (PR 1435): `git diff 554102e28 090ae4091 | grep -P '^[-+].*(palette_materials|PaletteMaterials)'` prints 0 lines. B9 does not touch the factory.
- Among this round's candidates, D6 (stale citations) is the only one near this work. If the Gate fixes the stale registry clause on the LEAD-143 row, that is a pool.tsv edit. Do it as the Gate's record edit or in D6, not both.

**The plan the check recommends.** Nothing better than the scout's verdict: no writer unit. I checked every option against the lint itself.
- L20 (scripts/sketch-lint.mjs, near line 1634) tells a writer to 'hand the value or a callable in from the script above, move a pure data file down, or move the fact to its owner; never list the pair'. The factory is not a pure data file. It holds 17+ static caches and builds ImageTexture, StandardMaterial3D and PanoramaSkyMaterial, and it uses WorkerThreadPool.
- L23 (near line 1734) forbids that kind of code in src/core.
- LAYERS is a fixed folder order: core,movement,build,combat,boss,world,presentation,ui,boot+dev+experimental+game.gd. Per-file placement does not exist, so the only way to place the factory lower is to add a folder layer, which is the change TADR-014 rejected.
The least-code path is the Gate's record edit: rewrite the LEAD-143 row so it says the 54 entries (52 `-> palette_materials.gd`, 2 `-> material_slots.gd`) leave module by module through view splits into src/presentation, the way C14 splits beacon.gd and beacon_look.gd. Drop the row's stale registry clause in the same edit. Optionally, the WORLD-07 row, which says palette_materials 'makes it LEAD-143's question', can point at the same verdict.

**What the brief must carry.**
- Searches I ran at 554102e28 (all with -P, against src/{movement,combat,build,world,boss}):
- `git grep -l -P 'palette_materials'` -> 52 files, every line exactly `const PaletteMaterials := preload("res://src/presentation/palette_materials.gd")`.
- `git grep -l -P 'PaletteMaterials\.'` -> 96 files.
- `git grep -h -o -P 'PaletteMaterials\.\w+' | wc -l` -> 310.
- `git grep -n -P 'PaletteMaterials(?![.\w])'`, without the preload lines -> 0, so no lower-layer script passes the script object as a value.
- src/core -> 0 mentions.
- `uid://3blqhc20yywd`, the factory's uid -> named only by its own .uid file.
- `git grep -l 'presentation/palette_materials' | wc -l` -> 131: src 81, tests 30, tools 8, assets 7, project-guide 4, baseline 1.
- Baseline, checked with node on a scratch copy of scripts/sketch-lint.baseline.json: L20 has 254 entries, 52 naming palette_materials and 2 naming material_slots. L16 (112 entries) and L14 (152) name neither file. L23 lists core/beacon.gd and core/word_budget.gd, and C14 removes beacon.gd from that list.
- The pool row edit must say the true reach: 52 loaders plus 44-45 subclasses that use the factory through an inherited constant, 310 call sites in the lower layers. It should also say a view split of a base class (enemy.gd, device.gd, stage_map.gd, stub_boss.gd) must carry its subclasses' calls before that L20 entry can leave.
- The registry note should give 6 rows in assets/registry.json plus 6 registry.d files, and say the LEAD-143 clause about src/core/palette.gd registry rows is already fixed (0 matches).
- LEAD-241 (combat/lamp_swarm.gd:50 `static var _painted`, built at line 108 with PaletteMaterials.solid) stays with T14. P3 does not touch it, and tools/test_batch_driver.gd is unchanged.
- Not settled: I did not re-run buildScriptGraph to recheck the claim that 51 of the 52 have a lower-layer loader. I only confirmed that sluice_valves.gd's one loader, world/contraptions.gd, is in the same layer. B9's head was not given. Godot was not run, and nothing here needed it.
