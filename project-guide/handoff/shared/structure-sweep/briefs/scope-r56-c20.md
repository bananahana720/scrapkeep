# Scope of unit C20, round 56

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C20: split the boss model loader from the boss intro card (LEAD-320)

**Why.** The lead's premise is half right. Splitting boss_model.gd alone removes no L20 entry. The entry `src/combat/mind_hand.gd -> src/boss/boss_model.gd` exists because combat (layer 4) loads a boss-layer file (layer 5). It goes away only if the model half moves down into src/combat.

The split is still what makes that move honest. The card half (CARD_LAYER, CARD_FADE_S, card_layer, card_panel, card_label, is_card_dismiss, dismiss_card, step_card) is screen UI used only by boss/mind_dress.gd and boss/waking_dress.gd, so it stays in src/boss. The model half is used by four boss scripts and mind_hand.gd.

I ran the move and split on a scratch git copy of the tip (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/c20sim):
- git recorded `R076 src/boss/boss_model.gd -> src/combat/boss_model.gd` and `R100` for its .uid.
- The L20 list fell from 250 to 249 entries.
- `node scripts/sketch-lint.mjs --sketch core-loop --base <base>` passed with 0 findings, because the two carried entries (bake_look, ink_outline) are matched through the rename.
- The L14 (127) and L16 (112) entry counts did not change.

Rejected options:
(a) Move the model half up to presentation: removes 2 entries but adds 4 new boss->presentation pairs, a net gain of 2 that the list's shrink check refuses.
(b) Move the whole file to combat without splitting: also -1 entry and about 20 fewer edited lines, but it puts boss-only screen-card code into combat.
(c) Hand a loader callable into mind_hand: the director, the parks and the spawner all spawn it, so this adds plumbing.
(d) Split with the model half in a new combat file and the cards left in boss_model.gd: git sees no rename, so the two carried presentation entries count as new and the check fails.

**Files it would change.**
- sketches/core-loop/src/boss/boss_model.gd (git mv to sketches/core-loop/src/combat/boss_model.gd)
- sketches/core-loop/src/boss/boss_model.gd.uid (git mv to sketches/core-loop/src/combat/boss_model.gd.uid)
- sketches/core-loop/src/boss/boss_card.gd (new)
- sketches/core-loop/src/boss/boss_card.gd.uid (new, from a Godot import)
- sketches/core-loop/src/boss/boss.gd
- sketches/core-loop/src/boss/mind_dress.gd
- sketches/core-loop/src/boss/requisition.gd
- sketches/core-loop/src/boss/waking_dress.gd
- sketches/core-loop/src/combat/mind_hand.gd
- sketches/core-loop/src/presentation/flourish_cues.gd
- sketches/core-loop/tools/kinetic_sheet_capture.gd
- sketches/core-loop/tools/test_batch_driver.gd
- sketches/core-loop/tests/anim_tell_fit_test.gd
- sketches/core-loop/tests/boss_bughunt_test.gd
- sketches/core-loop/tests/boss_clip_isolation_test.gd
- sketches/core-loop/tests/boss_owners_test.gd
- sketches/core-loop/tests/brindle_reel_test.gd
- sketches/core-loop/tests/ink_outline_test.gd
- sketches/core-loop/tests/mind_hand_surface_test.gd
- sketches/core-loop/tests/player_fx_brindle_test.gd
- sketches/core-loop/tests/test_batch_reset_test.gd
- sketches/core-loop/tests/support/colour_meanings.gd
- scripts/sketch-lint.baseline.json (only through --write-baseline)
- sketches/core-loop/CONTRACTS.md
- sketches/core-loop/ARCHITECTURE.md
- sketches/core-loop/src/combat/README.md

**Searches it ran.**
- git grep -n -P 'boss_model' TIP -- . : 37 lines in 3 groups. (1) Code and test sources: 6 preloads in src (boss/boss.gd:19, boss/mind_dress.gd:4, boss/requisition.gd:10, boss/waking_dress.gd:3, combat/mind_hand.gd:5, presentation/flourish_cues.gd:5), 2 in tools (kinetic_sheet_capture.gd:14, test_batch_driver.gd:77) and 9 test preloads. There are also path strings in tests/boss_owners_test.gd:110,117,123, tests/support/colour_meanings.gd:40, a file-name key in tests/unit/flash_comfort_case.gd:62 and a comment in tests/rig_loop_seam_test.gd:13. (2) Live docs and lint list: 3 L20 entries in scripts/sketch-lint.baseline.json (lines 443, 444, 534), ARCHITECTURE.md:18 and CONTRACTS.md:816. (3) Dated survey pages and the pool: boss-movement-build.md, combat.md and pool.tsv; scripts/ci/dated-records.json lists the two survey pages, so they are not edited.
- git grep -c -P 'BossModel\.' TIP -- . : boss.gd 3, mind_dress.gd 39, requisition.gd 20, waking_dress.gd 30, mind_hand.gd 12, anim_tell_fit_test 6, boss_bughunt_test 6, boss_clip_isolation_test 1, boss_owners_test 11, brindle_reel_test 1, ink_outline_test 2, mind_hand_surface_test 2, player_fx_brindle_test 1, rig_loop_seam_test 1 (a comment), test_batch_reset_test 3, kinetic_sheet_capture 2, test_batch_driver 1. presentation/flourish_cues.gd has 0: its preload at line 5 is the file's only mention of BossModel, so it is unused.
- git grep -n -P 'BossModel' (all uses outside the const lines): mind_hand uses only load_scene, player_of, hide_primitive, own_clips, loop_clip, blend_for and play. Card calls are 13 in mind_dress.gd (lines 265-342) and 7 in waking_dress.gd (lines 160-198); no other src file uses a card function.
- git grep -n -P 'CARD_LAYER|CARD_FADE_S' TIP -- sketches/core-loop : the definitions are boss_model.gd:6-7. mind_dress.gd:36-37 re-declares both from BossModel, and nothing reads those copies. The only other reader is boss_owners_test.gd:147-151.
- git show TIP:scripts/sketch-lint.baseline.json | grep boss_model|mind_hand : L20 holds 'boss/boss_model.gd -> presentation/bake_look.gd', 'boss/boss_model.gd -> presentation/ink_outline.gd' and 'combat/mind_hand.gd -> boss/boss_model.gd'. There is no L14 entry for boss_model.gd:_coloured, because test_batch_driver.gd:259 registers its reset.
- git grep -n -F 'uid://b5k4cnmxcpuau' TIP : only boss_model.gd.uid itself holds it. No scene, resource or preload refers to it by uid.
- Tests that scan by folder: tests/boss_owners_test.gd _boss_files() (src/boss plus 3 appended combat files) and its card_files list. tests/dress_coverage_test.gd only reads combat/roster_*.gd. tests/telegraph_timing_reactor_test.gd _pack_warns only reports, never gates. The combat_helper_owners_case patterns (take_damage, _point, get("radius"), CONTACT_KINDS after K9) match nothing in boss_model.gd. tests/unit/model_loads_case.gd does not list boss_model.gd, since it reads models only through ModelFile.kept. new_world_cost_test pins no boss_model site.
- git diff 5cf175c1e...adc0322d4 --stat (K9's own changes): chaser.gd, dunk.gd, line_cutter.gd, prop_crew.gd, ultimate.gd, presentation/audio.gd and tests/unit/combat_helper_owners_case.gd. None mentions boss_model, BossModel, mind_hand, flourish_cues, mind_dress or waking_dress, so there is no file overlap.
- Scratch simulation (git archive of the tip into scratchpad/c20sim, git init, the move and split by sed, then node scripts/sketch-lint.mjs --sketch core-loop --write-baseline and --base <base>): git diff --find-renames shows R076 for boss_model.gd and R100 for its .uid. L20 goes from 250 to 249 entries, the baseline diff is -3/+2 lines, and the lint passes with 0 findings. The combat copy was 208 lines and boss_card.gd 70.

**Parts.**
- **1. Move the model half down to combat, keeping its git identity.** `git mv sketches/core-loop/src/boss/boss_model.gd sketches/core-loop/src/combat/boss_model.gd` and the same for `boss_model.gd.uid` (uid://b5k4cnmxcpuau keeps its value). Keep the file name so git sees a rename (R076 measured) and the lint matches the two carried L20 entries to the base. The name also keys flash_comfort_case.gd:62. In the moved file, delete lines 6-8 (CARD_LAYER, CARD_FADE_S and the blank line after them) and lines 213-277 (card_layer, card_panel, card_label, is_card_dismiss, dismiss_card, step_card). Everything else stays as it is, including has_parts, hide_warden_body, signal_glow, strip/split helpers, BLENDS and play, the static _coloured cache and reset_for_tests.
- **2. New sketches/core-loop/src/boss/boss_card.gd (the card half, moved verbatim).** Use `extends RefCounted` and include `const CARD_LAYER := 40`, `const CARD_FADE_S := 0.45` and the six card functions, copied exactly from the old boss_model.gd lines 214-277. It loads nothing, so it adds no L20 entry, and it stays in the boss layer next to its only two callers. Run a Godot import with HOME set to a scratch folder (the brief's set-up `node scripts/import-stamp.mjs import`, or a headless --import) and commit the generated boss_card.gd.uid, because lint fails on a script that has no tracked .uid beside it (scripts/sketch-lint.mjs:1850).
- **3. Move every caller in the same commit.** Repoint every `preload("res://src/boss/boss_model.gd")` to `res://src/combat/boss_model.gd` and keep the const name BossModel. The files are src/boss/boss.gd, mind_dress.gd, requisition.gd and waking_dress.gd; src/combat/mind_hand.gd:5; src/presentation/flourish_cues.gd:5; tools/kinetic_sheet_capture.gd:14 and tools/test_batch_driver.gd:77; and tests anim_tell_fit_test, boss_bughunt_test, boss_clip_isolation_test, boss_owners_test, brindle_reel_test, ink_outline_test, mind_hand_surface_test, player_fx_brindle_test and test_batch_reset_test. In mind_dress.gd and waking_dress.gd, add `const BossCard := preload("res://src/boss/boss_card.gd")` and change each `BossModel.card_layer/card_panel/card_label/is_card_dismiss/dismiss_card/step_card` to `BossCard.` (13 calls in mind_dress, 7 in waking_dress). Change mind_dress.gd:36-37 to read `BossCard.CARD_LAYER` and `BossCard.CARD_FADE_S`, unless the brief approves deleting them (see the delete candidates). In tests/support/colour_meanings.gd:40, change the 'enemy' files path to res://src/combat/boss_model.gd.
- **4. boss_owners_test.gd follows the move without loosening.** In `_boss_files()`, append "res://src/combat/boss_model.gd" next to the three combat files already there; that is the precedent for owners that moved down. The has_parts owner expected at line 110 becomes ["res://src/combat/boss_model.gd"]. The card_files list (lines 116-120) becomes boss/boss_card.gd, combat/boss_model.gd, boss/mind_dress.gd and boss/waking_dress.gd, with expected owner ["res://src/boss/boss_card.gd"]. That is stronger than today, because it also asserts the model file holds no card code. Update the label to say boss_card.gd. Add `const BossCard := preload("res://src/boss/boss_card.gd")`. Lines 141-152 call BossCard.card_layer/card_panel/card_label/step_card and BossCard.CARD_LAYER/CARD_FADE_S (labels renamed to match); the 40 and 0.45 checks stay.
- **5. Lint baseline.** Run `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`; never edit by hand. Expected diff: remove 'combat/mind_hand.gd -> boss/boss_model.gd'. The two 'boss/boss_model.gd -> presentation/{bake_look,ink_outline}.gd' entries become 'combat/boss_model.gd -> ...'. L20 goes from 250 to 249 entries, and nothing else changes.
- **6. Docs (live pages only).** CONTRACTS.md:816: the shared GLB load, vertex colouring, BakeLook.dress and InkOutline.apply path is now `src/combat/boss_model.gd` (`BossModel`), and the boss cards' shared layer, panel, label, dismiss and fade are `src/boss/boss_card.gd` (`BossCard`). ARCHITECTURE.md:18: remove `boss_model.gd` from the src/boss row and name `boss_card.gd` there; add `boss_model.gd` to the src/combat row. src/combat/README.md: add one row to the file table for `boss_model.gd` (boss and ancient model load, dress and clip helpers). Do not edit the survey pages boss-movement-build.md and combat.md, which scripts/ci/dated-records.json lists, or pool.tsv; the Gate owns those records.

**Left, with reasons.**
- Do not split the model half further so that mind_hand loads only the 7 functions it calls (load_scene, player_of, hide_primitive, own_clips, loop_clip, blend_for, play). It would add a file and a layer for no L20 gain. The rest of the file is the same model and clip helpers.
- Leave has_parts and hide_warden_body in the model file. They are model helpers that only the boss dress scripts use, and combat already holds warden.gd. Keeping them in boss would mean a third file or putting them in the card file.
- tests/rig_loop_seam_test.gd:13 has the comment pointer `boss_model.gd:72`; loop_clip lands at line 69 after the cut. Leave it: the same comment already holds other stale pointers (for example mind_hand.gd:265, which is now line 330), and no check reads test-comment line pointers. D11 covers only the park stage pages.
- The survey pages project-guide/handoff/shared/structure-sweep/boss-movement-build.md and combat.md: dated records, never edited.
- Do not move the model half to presentation: L20 grows by a net 2 entries and the base comparison refuses it.

**Done looks like.** - sketches/core-loop/src/combat/boss_model.gd exists, and git sees it as a rename of src/boss/boss_model.gd (similarity about 76%). It holds no card code.
- sketches/core-loop/src/boss/boss_card.gd holds CARD_LAYER 40, CARD_FADE_S 0.45 and the six card functions verbatim, with a tracked .uid.
- No file under the repository names res://src/boss/boss_model.gd, except the dated survey pages and pool.tsv.
- mind_hand.gd loads only src/combat files plus ui/icons.gd for this concern.
- The L20 list in scripts/sketch-lint.baseline.json has 249 entries: the mind_hand -> boss_model entry is gone and the two presentation entries now name combat/boss_model.gd.
- `npm run sketch:lint` passes, and so does `node scripts/sketch-lint.mjs --sketch core-loop --base origin/entropy/gate`.
- boss_owners_test asserts has_parts has one owner (combat/boss_model.gd) and the card tokens have one owner (boss/boss_card.gd) across the dress scripts and both halves.
- One plain `npm run sketch:fast -- --base origin/entropy/gate` passes, and `npm run check:docs` and `npm run check:project` pass for the three Markdown edits.
- No number, timing, layer or text a player sees changes: every function body moves verbatim.

**Focused tests.**
- tests/boss_owners_test.gd (card owner, has_parts owner, CARD_LAYER 40, the fade at CARD_FADE_S)
- tests/boss_dress_test.gd, tests/stage_beats_test.gd and tests/world23_flourishes_test.gd (read the Waking intro card and the Mind's call-in and hired cards)
- tests/boss_bughunt_test.gd (load_scene, signal_glow, _vertex_coloured, strip_tracks, split_player)
- tests/mind_hand_surface_test.gd and tests/ink_outline_test.gd (mind_hand model load and dress)
- tests/test_batch_reset_test.gd (BossModel._coloured reset through tools/test_batch_driver.gd)
- tests/anim_tell_fit_test.gd, tests/boss_clip_isolation_test.gd, tests/brindle_reel_test.gd, tests/player_fx_brindle_test.gd and tests/rig_loop_seam_test.gd
- tests/colour_meanings_test.gd (through tests/support/colour_meanings.gd)
- tests/every_script_compiles_test.gd
- tests/unit_suite_test.gd (flash_comfort_case, bmb_seams_case, model_loads_case, combat_helper_owners_case, code_citations_case)
- node scripts/sketch-lint.mjs --sketch core-loop --base origin/entropy/gate, then one plain npm run sketch:fast -- --base origin/entropy/gate

**Risks.**
- Rename detection is what makes the base comparison pass. If the writer adds text to the moved file, or commits the model half as a new file while leaving cards in boss_model.gd, git stops seeing a rename. The two carried presentation entries then count as new and the shrink check refuses them. Keep the old file's name and its git identity (git mv first), and check `git diff --find-renames --name-status origin/entropy/gate` shows R for boss_model.gd before pushing.
- boss_card.gd.uid must come from a real Godot import, not a hand-written uid. Run the import with HOME set to a scratch folder under artifacts/local/.
- Writer rule 4: three lines look dead. They are presentation/flourish_cues.gd:5 (a BossModel preload with no use) and mind_dress.gd:36-37 (CARD_LAYER and CARD_FADE_S copies with no reader). The rule allows deleting only replaced code. Either repoint them (the safe default) and list them as delete candidates, or have the brief name them as approved deletions so the unit removes them in the same commit.
- boss_owners_test's has_parts expected owner changes from boss/boss_model.gd to combat/boss_model.gd. That follows the move (writer rule 1 allows a test to call the new owner), and widening the scanned set keeps the check as strong. A reviewer should still see it in the pull request text so it is not read as loosening a test.

**Not settled.**
- No Godot test ran. Every behaviour claim rests on reading the code and on function bodies moving verbatim; the scratch run checked only git rename detection and the Node lint.
- Whether the brief should approve deleting the three dead lines (flourish_cues.gd:5 and mind_dress.gd:36-37) or leave them repointed as delete candidates. That is the Gate's call under writer rule 4.
- Overlap with other candidates, at file level. K9: none (its 7 files are disjoint), so this unit can land after K9 with no rebase conflict expected. D11 (park pages and code_citations_case), C19 (game.gd _screen_key), T24 (bmb_seams_case) and T25 (tree_bot): no shared files. C21 (string reaches into private members in src/combat and src/presentation): its file list is not settled. This unit touches combat/mind_hand.gd and presentation/flourish_cues.gd by one preload line each and adds combat/boss_model.gd. None of those three holds a get/call/set/has_method("_...") reach today (a git grep found 0), so a clash is unlikely. If C21 does edit either file, land C20 first, since its edits are one line each and it is mechanical.
- Whether combat is the long-term home: if the boss dress scripts and mind_hand's dress later move into presentation, the model loader would follow. Today combat is the lowest layer that loads it, and the only placement that shrinks the L20 list.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Part 1 says to delete lines 213-277 of the moved file. Line 212 is also blank, so cutting from 213 leaves the file ending in an extra blank line ("return true\n\n"). The cut should be lines 212-277 together with lines 6-8. I ran exactly that on a scratch git copy (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/c20check). The file ends at 'return true\n', is 208 lines long and shows R076, with R100 for the .uid. That matches the scout's own '208 lines', so its simulation must have cut from 212 even though the plan text says 213.
- Part 4 says 'the 40 and 0.45 checks stay'. boss_owners_test.gd:146-151 has no literal 40 or 0.45. It compares layer.layer to BossModel.CARD_LAYER and steps the fade by BossModel.CARD_FADE_S. Only the label text says 'layer 40'. Nothing breaks, but the values are held only because the constants are copied verbatim into boss_card.gd. No test pins the numbers, so the reviewer has to diff them by eye.
- Minor: the scout counts 13 card calls in mind_dress.gd. That is right, and there are 15 BossModel card mentions once the two const lines 36-37 are included. The brief should say so, so the writer does not hunt for 2 missing calls.

**Overlap with the unit in flight.**
- K9 (PR 1489, head adc0322d4) does not overlap. `git diff --stat 5cf175c1e...adc0322d4` lists only chaser.gd, dunk.gd, line_cutter.gd, prop_crew.gd, ultimate.gd, presentation/audio.gd and tests/unit/combat_helper_owners_case.gd. None of their diff lines mention boss_model, BossModel, mind_hand, flourish_cues, mind_dress, waking_dress or anim_tell. K9 adds CONTACT_KINDS patterns to combat_helper_owners_case. Those patterns, and the case's other src/combat scans (RETIRED, POSTURE_FIGHT, PRIVATE_PROBE has_method("_..."), get("radius"), take_damage, _point), match nothing in boss_model.gd. Its only has_method call is has_method("visual_rig"), which is public.
- C21 (string reaches into privates in src/combat and src/presentation): I grepped `(get|call|set|has_method|call_deferred)\(\s*"_` in mind_hand.gd, flourish_cues.gd, boss_model.gd, mind_dress.gd, waking_dress.gd, boss.gd and requisition.gd and got 0 in each. The test reaches BossModel._coloured and BossModel._vertex_coloured (test_batch_reset_test.gd:518-522, boss_bughunt_test) are direct member reads in tests, not string reaches in src. If C21's brief ever names mind_hand.gd or flourish_cues.gd, land C20 first, because C20 changes one preload line in each.
- T24 does not overlap at the file level, but its file shows a constraint. bmb_seams_case.gd:258-265 fails if mind_dress.gd has any indented preload(, so the new BossCard preload must be a top-level const.
- D11, C19 and T25 share no files. code_citations_case CITING lists only the park stage pages and park JSON, and none of them names boss_model or the card functions.

**The plan the check recommends.** The scout's plan stands, and I found no plan that leaves less code and still shrinks L20. I checked each alternative:
- Moving mind_hand.gd up to src/boss adds an entry, because combat/fleet.gd:25 preloads it (fleet is the spawner side).
- Putting the card half in src/ui adds 2 boss->ui entries.
- Moving the whole file to combat unsplit gives the same -1 entry with fewer edited lines, but it puts CanvasLayer, InputMap and Label card code into combat. If the Gate wants the smallest diff, this is the only cheaper valid option, and it drops boss_card.gd, its .uid, the 20 call-site edits and the card_files change.
- The split variant with a new combat file and the cards left behind fails. TADR-014 decision 5 excuses a moved offence only through a git rename, or through a split inside one directory. boss->combat is a different directory, so keeping git identity (git mv, then cut) is required.
Recommendation: keep the split as scoped, with the corrected cut range (6-8 and 212-277).

**What the brief must carry.**
- Cut lines 6-8 and 212-277 (not 213-277) from the moved sketches/core-loop/src/combat/boss_model.gd, so the file ends at has_parts' 'return true' with one newline. Expected result: 208 lines, and `git diff --find-renames --name-status origin/entropy/gate` shows R076 for boss_model.gd and R100 for its .uid. Do `git mv` before any edit, and add no text to the moved file.
- In mind_dress.gd and waking_dress.gd, add `const BossCard := preload("res://src/boss/boss_card.gd")` as an unindented top-level line. tests/unit/bmb_seams_case.gd:258-265 fails if mind_dress.gd has an indented preload(. Expect 13 call edits plus the 2 const lines at 36-37 in mind_dress.gd (15 BossModel card mentions), and 7 in waking_dress.gd.
- Keep the file name boss_model.gd, for two reasons:
- tests/unit/flash_comfort_case.gd EXEMPT key 'boss_model.gd:own.emission_energy_multiplier' matches by path.get_file() across all of res://src/.
- The moved file enters flash_comfort_case SCAN_DIRS (res://src/combat/). Its signal_glow line `own.emission_energy_multiplier = energy` does not match TIME_VARYING, so nothing new is flagged.
The anim_tell_fit_test labels 'boss_model.gd BLENDS' also stay correct.
- boss_card.gd must be `extends RefCounted`, load nothing, and hold CARD_LAYER := 40, CARD_FADE_S := 0.45 and the six functions copied byte for byte from the old lines 214-277. No test pins the literal 40 or 0.45 (boss_owners_test compares against the constants), so the pull request text must quote both values and the reviewer must diff the bodies. Generate boss_card.gd.uid with the set-up import (`HOME=$PWD/artifacts/local/mac-home node scripts/import-stamp.mjs import`) and commit it, because lint L18 (scripts/sketch-lint.mjs lintL18) fails a .gd with no tracked .uid.
- boss_owners_test.gd changes:
- Append res://src/combat/boss_model.gd in _boss_files() (line 31), or the has_parts owner check at line 110 returns [] and fails.
- card_files becomes [boss/boss_card.gd, combat/boss_model.gd, boss/mind_dress.gd, boss/waking_dress.gd] with the expected owner [boss/boss_card.gd].
- Lines 141-152 call BossCard.
Say in the pull request text that these are owner-path follows under writer hard limit 1 and that no check is loosened.
- Repoint `const BossModel := preload(...)` in presentation/flourish_cues.gd:5 even though nothing uses it. Repoint mind_dress.gd:36-37 to BossCard.CARD_LAYER and BossCard.CARD_FADE_S; nothing reads them, as `git grep -w 'CARD_LAYER|CARD_FADE_S'` finds only boss_owners_test reads of BossModel.*. List all three lines as delete candidates under writer hard limit 4, unless the Gate names them as approved deletions in the brief.
- Run the lint with --base and the baseline write. The L20 diff should be exactly: 'combat/mind_hand.gd -> boss/boss_model.gd' removed, and the two 'boss/boss_model.gd -> presentation/{bake_look,ink_outline}.gd' entries renamed to combat/boss_model.gd, leaving 249 entries. Write the baseline only with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`. In the pull request text, say that the two presentation loads move down with the file (combat -> presentation is still upward) and that the net gain is one entry. TADR-014 describes combat as 'weapons, enemies, telegraphs, damage and drops', so name the boss model loader as a stretch the Gate accepted.
- Optional: tests/rig_loop_seam_test.gd:13 'boss_model.gd:72' becomes stale, because loop_clip moves to line 69. No check reads it (code_citations_case CITING covers only park pages). Either leave it as the scout says, or change 72 to 69 in that comment, which edits an existing comment and adds none. The brief should pick one so the writer does not decide alone.
- Searches the brief can cite (all at 5cf175c1e):
- `git grep -n -P 'boss_model'` gives 37 lines in 26 files, all covered.
- `git grep -n -F uid://b5k4cnmxcpuau` finds only the .uid itself.
- No tests, tools or scripts use dynamic `src/boss/" +` paths, and no registry.d loader names boss_model.
- Folder scans that will now see the file in src/combat all pass on reading: dress_coverage_test (roster_* only), warden_reach_ins_case (warden owners only), world_constants_case (layer consts), ui_leaves_case, context_heading_test, profile_purity_test and threat_sites_test.
- colour_meanings.gd:40 must be repointed, or colour_meanings_test fails 'enemy domain file ... exists'.
