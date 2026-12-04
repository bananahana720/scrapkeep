# Scope of unit G50, round 58

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G50: widget builders above src/core (LEAD-163, first slice)

**Why.** At the tip, L23 checks only src/core, and its list holds one file (core/word_budget.gd). If L23's full class set were run over src/movement, build, combat, boss and world, it would flag 121 files on 844 lines. Most of those build meshes, which TADR-014 allows. Narrowed to the screen-widget classes, the same scan finds 9 files on 79 lines, and nothing stops a tenth. I checked whether any of the named widget code could move up now, and every move either grows the L20 list or needs a layer decision:
(1) Moving victory_lap.gd whole to ui or presentation removes 2 L20 entries. It adds a new one, because world/stage_beats.gd:306 holds the path string "res://src/world/victory_lap.gd", which the graph counts as a load. baselineGrowth refuses that entry: the old name was never an upward pair, so the rename does not excuse it.
(2) Pulling only the lap's overlay (_build_overlay, _label, _show_word, _step_overlay and 5 Label/CanvasLayer fields) into ui means passing it in through core/flow.gd. Flow builds the lap with `_victory_lap.new()` at flow.gd:1098, and game.gd:310 hands the script to flow.setup. That adds plumbing through core for four labels.
(3) mind_dress.gd and waking_dress.gd are loaded by boss/mind.gd:9 and boss/waking.gd:8. boss_card.gd, the 70-line widget helper C20 split out, is loaded only by those two. Moving any of the three up makes new boss->ui or boss->presentation pairs.
(4) camp_hub.gd is loaded only by game.gd:64, so a move would take its 14 L20 entries off. But it is the 1166-line camp stage, and TADR-014 names lifting the camp_* scripts into their own layer as a record change. That is a decision for the Gate or Andrew, not this unit.
(5) The path of camp_sandbox.gd is pinned in scripts/ci/selection-mutation.test.mjs at lines 59, 61, 66 and 155, which T25 owns.
So the first whole slice is the guard: a sibling rule, L26, with a list that may only shrink, holding today's 9 files. It changes nothing a player sees or hears, adds no runtime layer, and the list becomes LEAD-163's work queue.
It has to be a new rule ID, not a wider L23. baselineGrowth skips only a rule key the base list lacks (sketch-lint.mjs: `if (!Object.hasOwn(before, rule)) continue;`). Adding 9 entries to L23 would fail the --base check and the pre-push hook. The commit that added L23 (cc70e44df) touched exactly the five files this plan names.
Recount at the tip, against the lead's figures: boss_model.gd is now combat/boss_model.gd and names no L23 class. boss/boss_card.gd is a sixth real widget builder the lead does not name. boss/waking_dress.gd also builds a card layer. build/fabricators.gd, build/reward_gates.gd and world/device.gd only type WorldPrompt (src/ui/world_prompt.gd) nodes as Label.

**Files it would change.**
- scripts/sketch-lint.mjs
- scripts/sketch-lint.test.mjs
- scripts/sketch-lint.baseline.json
- adr/TADR-014-source-layer-order.md
- AGENTS.md

**Searches it ran.**
- git -C <probe> show ${TIP}:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -n -P 'LEAD-163|G50' -> 2 rows: LEAD-163 (line 382, open) and LEAD-173 (line 392, which names mind_dress, camp_hub and victory_lap as the three widget builders to move up)
- git -C <probe> grep -n -P 'L23' ${TIP} -- scripts/sketch-lint.mjs -> 6 hits: BASELINE_RULES L23 keys (line 39); lintL23 at 1780, wired only as lintL23(srcFiles) with dir='core' at 2179
- node on a scratch archive: lintL23(files, dir) per directory -> core 1 file / 15 lines, movement 2/12, build 9/83, combat 56/266, boss 10/79, world 44/404
- the same scan keeping only Control-family names (SCREEN_CLASSES minus Label3D, CanvasItem, Node2D, ImageTexture, \w+Mesh, SurfaceTool) -> 9 files / 79 lines: world/camp_hub.gd 21, boss/boss_card.gd 17, world/victory_lap.gd 14, boss/mind_dress.gd 11, boss/waking_dress.gd 5, world/camp_sandbox.gd 5, build/reward_gates.gd 4, build/fabricators.gd 1, world/device.gd 1; combat 0, movement 0
- class tally across the five layers: Label 6 files, CanvasLayer 6, Control 6, VBoxContainer 4, ImageTexture 6 (all mesh/terrain textures), CanvasItem 1 (boss/mind.gd:155, a visibility type test), MeshInstance3D.new() 107
- git -C <probe> grep -n -w 'Label' ${TIP} -- build/fabricators.gd build/reward_gates.gd world/device.gd -> 6 hits, all type annotations of WorldPrompt nodes
- git -C <probe> grep -n -P 'src/(boss|world)/<name>\.gd' over *.gd, *.tscn, *.tres and scripts/* -> loaders: mind_dress (boss/mind.gd, presentation/bake_warm.gd, world/stage_beats.gd x2, 10 tests or tools); waking_dress (boss/waking.gd, stage_beats.gd, 6 tests or tools); victory_lap (game.gd:42, stage_beats.gd:306, 3 tests); camp_hub (game.gd:64, sketch-lint.mjs:310 LIGHT_OWNERS, 5 tests); camp_sandbox (ui/camp_enemy_picker.gd, world/camp_hub.gd, 3 tests, selection-mutation.test.mjs x4); boss_card (boss/mind_dress.gd, boss/waking_dress.gd, tests/boss_owners_test.gd)
- node on baseline.json -> L23 = [core/word_budget.gd]; L20 = 249 entries, of which camp_hub 14, mind_dress 5, waking_dress 2, victory_lap 2; L16 lists mind_dress, waking_dress and victory_lap
- git -C <probe> grep -c -P '\bL26\b' ${TIP} -- scripts project-guide adr AGENTS.md CONTRIBUTING.md -> no match (rc 1), so L26 is free at the tip
- git -C <probe> grep -n -P '\bL23\b|lintL23|SCREEN_CLASSES' ${TIP} -> AGENTS.md:39, adr/TADR-014:25, sketch-lint.mjs (39, 1736, 1764, 1780-1806, 2179), sketch-lint.test.mjs (46, 745, 2040-2174), baseline.json:687
- git -C <probe> show --stat cc70e44df (the commit that added L23) -> AGENTS.md, TADR-014, baseline.json, sketch-lint.mjs, sketch-lint.test.mjs
- git -C <probe> ls-tree -r --name-only ${TIP} -- sketches/core-loop/src | grep boss_model -> only src/combat/boss_model.gd, with 0 L23 names

**Parts.**
- **Split the class set in scripts/sketch-lint.mjs.** Near line 1736, split SCREEN_CLASSES into two exported lists. WIDGET_CLASSES holds Theme, StyleBox\w*, Font, FontFile, FontVariation, SystemFont, Control, \w+Container, the Button pattern, CheckBox, Label, RichTextLabel, Panel, the Rect pattern, LineEdit, TextEdit, \w*ProgressBar, the H/V Slider/Separator/ScrollBar pattern, SpinBox and CanvasLayer. DRAWING_CLASSES holds Label3D, CanvasItem, Node2D, ImageTexture, \w+Mesh and SurfaceTool. Then `export const SCREEN_CLASSES = [...WIDGET_CLASSES, ...DRAWING_CLASSES]`, so L23 matches exactly as before: with \b on both sides, the order of the alternatives cannot change a match. Build one more regex, widgetClass, from WIDGET_CLASSES.
- **Add lintL26 beside lintL23, sharing the line scan.** Lift lintL23's per-line loop (codeLines, then scanGdLine, then collecting the names) into one private helper that takes the files, the rule id, the name matcher and a message function. lintL23 keeps its signature and its exact message. Add `export function lintL26(files)`. It reads the files whose srcDir lies strictly between core and presentation in LAYERS (`LAYERS.slice(1, LAYERS.findIndex((l) => l.includes("presentation"))).flat()`, which today is movement, build, combat, boss and world), matches widgetClass only, and does not check BUILT_SCREEN_CLASSES. On an empty read it fails with `read no scripts under src/movement, src/build, src/combat, src/boss or src/world, so L26 checked nothing; run the lint from a full checkout`. Its message names the classes, says src/<dir> sits below presentation and ui (LAYER_RECORD), and gives the way out: build the widget in presentation or ui and hand in what it needs, or move the script up; never list the file. Add `L26: { shape: "keys" }` to BASELINE_RULES, and push `...lintL26(srcFiles)` next to lintL23 at line 2179. Add no comment.
- **Write the list.** Run `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`; never edit the list by hand. The new L26 list must be exactly these 9 entries: src/boss/boss_card.gd, boss/mind_dress.gd, boss/waking_dress.gd, build/fabricators.gd, build/reward_gates.gd, world/camp_hub.gd, world/camp_sandbox.gd, world/device.gd, world/victory_lap.gd, each prefixed with sketches/core-loop/. No other list may change.
- **Tests in scripts/sketch-lint.test.mjs.** Import lintL26. Add `L26: []` to the empty-baseline shape near line 745. Add four tests in the L23 style:
(a) L26 fails a planted script in each of the five directories that names a widget as a constructor (Label.new()), a base class (extends Control), a type (var x: CanvasLayer), a typed array (Array[VBoxContainer]) and a cast (as StyleBoxFlat), with the exact message checked once.
(b) It passes the same layers naming MeshInstance3D.new(), StandardMaterial3D.new(), BoxMesh, SurfaceTool, Label3D, ImageTexture and `is CanvasItem`; widget names inside strings, triple-quoted strings and comments; and Label.new() in files under src/core, src/presentation and src/ui (core stays L23's).
(c) It fails on an empty read.
(d) A tree test: baselineFrom(lintSketch('core-loop') L26 findings).L26 equals the 9 paths, baseline.L26 equals it, and a planted extra path fails applyBaseline.
Leave every existing L23 test unchanged.
- **Record the rule.** In adr/TADR-014-source-layer-order.md, add one paragraph after 'What core may not name': 'What the run's layers may not name'. Lint rule L26 fails a script under src/movement, build, combat, boss or world that names a class in WIDGET_CLASSES; those layers may build meshes and materials. Its list of today's files only shrinks. In AGENTS.md row 7 (line 39), append 'L26 no screen widget between src/core and src/presentation' after the L23 clause. Neither page is in scripts/ci/dated-records.json.

**Left, with reasons.**
- Moving victory_lap.gd whole. It removes 2 L20 entries but adds world/stage_beats.gd -> <new path>, because of the owner string at stage_beats.gd:306, and baselineGrowth refuses that entry.
- Extracting victory_lap's overlay into src/ui. It needs a second hand-in through core/flow.gd's setup (flow.gd:95/1098, game.gd:310) for 4 labels, which adds plumbing rather than removing it. Revisit when flow's lap hand-in is reshaped.
- Moving mind_dress.gd, waking_dress.gd or boss_card.gd up. boss/mind.gd:9 and boss/waking.gd:8 load the dresses, and the dresses load boss_card, so any move makes new upward pairs. Moving boss_card to ui while dropping mind_dress's ui_fonts and ui_tokens loads only trades entries through the split excuse and fixes nothing.
- Moving camp_hub.gd. Only game.gd loads it, so a move would clear its 14 L20 entries, but TADR-014 reserves lifting the camp scripts into a camp layer as a record change. That is a separate unit and needs the Gate's call.
- Moving camp_sandbox.gd. Its path is pinned in scripts/ci/selection-mutation.test.mjs (lines 59, 61, 66, 155), which T25 owns.
- The ImageTexture, Label3D, mesh and material uses across 121 mid-layer files. The record allows them, so they are not in L26's class set.
- Retyping `var prompt: Label` to WorldPrompt in device.gd, fabricators.gd and reward_gates.gd to shorten the list. That is a later cleanup, and reward_gates.gd is also on LEAD-173.

**Done looks like.** The unit is done when all of these hold:
- npm run sketch:lint passes with the new L26 list of exactly 9 files, and every other list in scripts/sketch-lint.baseline.json is byte-identical.
- The four new L26 tests and every existing L23 test pass in node scripts/sketch-lint.test.mjs.
- Planting `var l := Label.new()` in any file under src/world that is not on the list fails L26, and the same line under src/ui passes.
- TADR-014 and AGENTS.md row 7 name L26.
- No .gd file changed.
- One plain `npm run sketch:fast -- --base origin/entropy/gate` passes, along with npm test, node scripts/ci/format-changed.mjs --base origin/entropy/gate, npm run lint:js, npm run check:docs and npm run check:project.
- A draft pull request is open against entropy/gate, and LEAD-163 records that the guard has landed and the 9-file list is the queue for the moves.

**Focused tests.**
- node --test scripts/sketch-lint.test.mjs
- npm run sketch:lint
- npm run sketch:fast -- --base origin/entropy/gate (one plain call; it picks the Node tests and the lint, and no Godot test should be picked because no .gd file changes)
- npm test
- npm run lint:js
- node scripts/ci/format-changed.mjs --base origin/entropy/gate
- npm run check:docs
- npm run check:project

**Risks.**
- Rule-ID collision with G49 (a lint rule for one-line forwarding copies). That unit will also take the next free ID and touch sketch-lint.mjs, its test (including the empty-baseline shape near line 745), baseline.json and AGENTS.md row 7. The Gate should fix the IDs in the briefs (for example G49 = L26, G50 = L27) and land them one after the other; the second rebases, and the conflicts are mechanical.
- G48 (tests for L25 wiring and receipts name scope) probably edits scripts/sketch-lint.test.mjs too, so its conflicts would be text-only. Either order works.
- No overlap with T25 or C22. No file either unit owns is touched, and no combat file is on the L26 list (0 combat files name a widget class).
- D13 (stale line pointers in design pages) might touch adr/TADR-014. If it does, land D13 first and rebase.
- The helper lifted out of lintL23 must keep L23's message text and finding order byte-for-byte. The existing test at sketch-lint.test.mjs:2071-2077 pins the message.
- If a merge before G50 lands adds or removes a widget name in one of the 9 files, --write-baseline still yields the right list. A merge that adds a new widget builder in those layers would make the list longer than 9; the writer must check the tree test's expected list against a fresh scan at its base.

**Not settled.**
- Whether CanvasItem belongs in the widget set. I put it with the drawing classes, so boss/mind.gd:155, a visibility type test, stays off the list. A reviewer may prefer to keep it.
- The final rule ID (L26 or L27) depends on the order the Gate gives G49 and G50.
- I did not run the full lintSketch or the sketch-lint test file on a prototype. The 9-file count comes from filtering lintL23's own per-line findings for the five directories, which use the same scanner the new rule would.
- Whether the later move slices should start with the camp-layer decision (TADR-014's camp directory above ui, which would clear camp_hub's 14 L20 entries) or with the victory lap's hand-in. That is a call for the Gate or Andrew, not this unit.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- The scope missed five files that build the same widget. WorldPrompt (src/ui/world_prompt.gd, `extends Label`) is built with `.new()` in 8 files between core and presentation: boss/requisition.gd, build/fabricators.gd:303, build/reward_gates.gd:448, combat/actives/active_rack.gd, world/bay.gd, world/cracked_cache.gd:144, world/device.gd:28 and world/event_view.gd. L26 lists only fabricators, reward_gates and device, and only because they also write the type `Label`. The other five build the identical widget and stay off the list. Seven of the eight already have an L20 entry `-> ui/world_prompt.gd`. cracked_cache.gd reaches WorldPrompt with no preload of its own (it uses the inherited const), so neither L20 nor L26 sees it. Search: `git grep -c -P 'WorldPrompt\.new\('` over the five layers gave 8 files; L20 has 7 world_prompt entries.
- None of the planned edits breaks a test. These are the only places that name the baseline or the rule set outside sketch-lint.mjs: scripts/hooks/pre-push.mjs, which uses baselineGrowth (base has no L26 key, so it skips), scripts/sketch-nightly.mjs and scripts/gate/words-on-screen-receipt.mjs, which read baseline.json for other rules, and pre-push.test.mjs:185. No Godot test or tool reads baseline.json, AGENTS.md or TADR-014. `git grep -P '\bL2[34]\b'` in scripts outside the three lint files found nothing.

**Claims in the scope that are wrong.**
- 'build/fabricators.gd, build/reward_gates.gd and world/device.gd only type WorldPrompt (src/ui/world_prompt.gd) nodes as Label' is only half right. The six `Label` hits are type annotations (fabricators:339; reward_gates:446, 550, 559, 575; device:16), but each of those files also builds the widget itself (WorldPrompt.new() at fabricators:303, reward_gates:448, device:28). So 3 of the 9 list entries are there by accident of how the type is written, not because those files build more widgets than requisition, active_rack, bay, event_view or cracked_cache.
- 'Nothing stops a tenth' and 'the list becomes LEAD-163's work queue' overstate the guard. L26 only sees engine class names. A tenth widget builder that goes through a ui script (WorldPrompt.new(), ChoiceButton, Keycap, CallerTile) passes L26. Only L20 sees it, and only when it is a new pair. The real move queue is the 6 widget files (camp_hub, victory_lap, mind_dress, waking_dress, boss_card, camp_sandbox) plus LEAD-173, not all 9 entries.
- The 'leave' item that retypes `var prompt: Label` to WorldPrompt 'to shorten the list' would empty three entries without moving any widget. That games the guard. It is not a cleanup that pays down LEAD-163.
- The 'done' list says LEAD-163 records the landing. A writer does not edit pool.tsv or STRUCTURE-SWEEP.md: the 'Hand in' section ends at the draft pull request, and the Gate's land-and-record step writes the records (for example commit 0367db836 'Structure sweep records: D12 landed').
- The AGENTS.md row 7 edit is presented as required. It is optional: L24 and L25 are not named there, and only L23's commit (cc70e44df) touched AGENTS.md. It is harmless: AGENTS.md is 18,514 bytes against check-agents' 24,000-byte cap.
- Everything else I re-ran matched. The count is 9 files and 79 lines (camp_hub 21, boss_card 17, victory_lap 14, mind_dress 11, waking_dress 5, camp_sandbox 5, reward_gates 4, fabricators 1, device 1; combat 0, movement 0). L23 is wired only for core (sketch-lint.mjs:2179). baselineGrowth skips a key the base list lacks (line 724). L26 is free in scripts/. The line numbers hold: stage_beats.gd:306, flow.gd:95/1098, game.gd:310, mind.gd:9/155, waking.gd:8, and selection-mutation.test.mjs:59/61/66/155. boss_card is loaded only by the two dresses and boss_owners_test. L20 entries: camp_hub 14, mind_dress 5, waking_dress 2, victory_lap 2.

**Overlap with the unit in flight.**
- T25: no file overlap. The unit does not touch scripts/sketch-fast.mjs or scripts/ci/selection-mutation.test.mjs, and node-tests.mjs needs no change.
- C22: no file overlap, and no combat file is on the L26 list.
- G49 (lint rule for one-line forwarding copies) will also claim the next free ID, L26. It will touch the same five files: sketch-lint.mjs (BASELINE_RULES and the lintSketch wiring near line 2179), sketch-lint.test.mjs (the empty-baseline deepEqual at lines 725-747), baseline.json, AGENTS.md row 7 and probably TADR-014 or another record. The Gate must fix the IDs in both briefs and land the two one after the other; the second rebases and runs --write-baseline again.
- G48 (L25 wiring tests, LEAD-359) edits sketch-lint.test.mjs, and probably lintSketch's L25 calls at lines 2161-2175, next to the L26 wiring line 2179. Any conflict is text only, and either order works.
- C24 (dead tally and test-only members in build and combat, likely LEAD-167) may edit build/fabricators.gd. Line 339 is not on its path, but if C24 lands first and drops or renames a `Label` line, L26's expected list changes. The writer must rebuild the 9-path tree test from a fresh scan at its own base.
- D13: TADR-014 holds no line pointers, so I expect no overlap.

**The plan the check recommends.** Keep the guard, with a smaller diff. Leave SCREEN_CLASSES byte-identical and do not reorder it. Add one short `DRAWING_CLASSES` list (Label3D, CanvasItem, Node2D, ImageTexture, \w+Mesh, SurfaceTool) and build `widgetClass` from `SCREEN_CLASSES.filter((name) => !DRAWING_CLASSES.includes(name))`. Then L23's regex and messages cannot change, and the existing L23 tests need no check that order is safe. Lift the line loop into one private helper that both lintL23 and lintL26 call, as scoped. Call lintL26 only inside the existing `sketch === "core-loop"` branch. In TADR-014, add the new rule's paragraph and one bullet under 'What the rule does not see': a widget built through a ui script (WorldPrompt.new() in 8 files, ChoiceButton or Keycap in camp_hub) is L20's to see, not L26's. Leave every move and every retype as scoped, and add the WorldPrompt retype to the 'do not' list rather than to later cleanups.

**What the brief must carry.**
- The rule ID is fixed by the Gate (L26 or L27, depending on G49's order). Land in series with G49, and rebase whichever lands second.
- Do not retype `Label` to WorldPrompt, or rename anything, to shorten the L26 list. An entry leaves only when its file stops building widgets or moves up.
- The writer does not edit project-guide/handoff/shared/structure-sweep/pool.tsv or STRUCTURE-SWEEP.md. The Gate records LEAD-163.
- Keep SCREEN_CLASSES, lintL23's messages and L23's finding order byte-identical, and leave every L23 test (sketch-lint.test.mjs:2040-2174) unchanged.
- Add `L26: []` (or the ID the Gate fixes) to the baselineFrom deepEqual at sketch-lint.test.mjs:725-747, or that test fails.
- Before writing the tree test, rescan the layers between core and presentation for widget-class names at your own base. The expected list is that scan, 9 files at 0367db836. Write the list with `--write-baseline` only, then confirm with git diff that only the new key changed in baseline.json.
- TADR-014 must state the blind spot: widgets built through a ui script (WorldPrompt.new() in boss/requisition, build/fabricators, build/reward_gates, combat/actives/active_rack, world/bay, world/cracked_cache, world/device and world/event_view) are not seen by L26. cracked_cache reaches WorldPrompt through an inherited const, so neither L20 nor L26 sees it.
- The AGENTS.md row 7 clause is optional (L24 and L25 are not listed there). If added, keep it to one clause.
- Checks: node --test scripts/sketch-lint.test.mjs, npm run sketch:lint, npm run lint:js, node scripts/ci/format-changed.mjs --base origin/entropy/gate, npm run check:docs, npm run check:project, npm test, and one plain npm run sketch:fast -- --base origin/entropy/gate. It should pick no Godot test, because no .gd file and nothing a Godot test reads changes. If it picks one, report it rather than rerun with --test.
