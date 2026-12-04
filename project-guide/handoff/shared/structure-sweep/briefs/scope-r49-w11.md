# Scope of unit W11, round 49

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** W11: WORLD-10 rechecked after G33 (LEAD-282)

**Why.** Leave it. G33 did not change the verdict. The ward and plate seam still cannot leave activities.gd as one file, and none of the other four seams can leave cleanly either.

**What G33 changed.** It changed a single line of movedBySplit in scripts/sketch-lint.mjs (commit c94de1b50). When no rename is found, the fallback is now the gone entry itself rather than "". That only narrows the allowance, and only for root-level entries. Split forgiveness only applies to a base entry that has gone: splitExcused looks only at base keys that are no longer present. activities.gd keeps its own L20 entry `src/world/activities.gd -> src/presentation/craft_prop_meshes.gd`, because 21 PropMeshes lines outside the seam stay (_build_interior 2, _greybox_cache 2, _dress_door 6, _chalk_tally 2, _hang_glove 6, _solid 1, _mesh_box 1, _mesh_cylinder 1). So no base entry is gone, and movedBySplit is never reached for the new entry.

**The check run.** I checked this on a scratch copy of the tip, not by reading alone. activities.gd, activity_view.gd and craft_prop_meshes.gd are byte-identical between 6fe1e4a59, where W10 was scoped, and b248c795d. The base lint passes with L16=112, L20=254 and L14=139. L14 was 145 at W10; T15 removed 6 entries.

**Exact lint output, whole ward and plate seam** (MendWard, LorePlate, the wards and plates vars, and lines 2482-2639) moved to src/world/wards_and_plates.gd, loading Palette, PropMeshes, Secrets and ModelKit, not activities.gd:
- Without a baseline edit: `L20 sketches/core-loop/src/world/wards_and_plates.gd:4 loads src/presentation/craft_prop_meshes.gd, a script in a higher layer: world is layer 6 and presentation is layer 7 (adr/TADR-014-source-layer-order.md).` / `sketch-lint fail: 1 findings ... L16=112 ... L20=254`.
- After `--write-baseline`, the baseline gains exactly one line, the new pair: `BASELINE scripts/sketch-lint.baseline.json:1 L20 list grew from 254 to 255 entries (new: sketches/core-loop/src/world/wards_and_plates.gd -> sketches/core-loop/src/presentation/craft_prop_meshes.gd): fix the offence instead of listing it / An offence that moved with a split file passes only when it stays inside one directory, or goes where git renamed its file` / `sketch-lint fail: 1 findings ... L20=255`.
- L16 stayed at 112. The new file is outside the loop, so the only blocker is L20, and it is unchanged.

**The other four seams.** Each was simulated on the same copy, with the seam's functions moved into a new src/world file that loads only what the seam uses:
- **Seam 2, stocktake yard and muster** (1982-2192: yard_standing, _watch_yard, _muster_lands, clear_ground, ground_fault, _keep_off, _yard_*, _forfeit_yards, _relay_miniboss). Fails: `L16 sketches/core-loop/src/world/yard_sim.gd:1 in a 100-file script dependency cycle (depends on src/world/interact.gd)`. It needs Interact.luck_seed at 2147 and 2184. It also calls _finish (1), _planar (3), _alive (1) and RULES, and every function takes `s: Site`, an inner class of activities.gd. Typing Site means loading activities.gd, which is the loop again. Leaving Site untyped and calling host._finish adds calls both ways and a reach into a private member. Callers: stocktake_muster_test 13 hits, stocktake_yard_test 9.
- **Seam 5, hold-the-relay and surge** (1807-1981). Fails even with Site left untyped: `L16 sketches/core-loop/src/world/relay_surge.gd:1 in a 100-file script dependency cycle (depends on src/world/event_director.gd, src/world/interact.gd, src/world/surge_course.gd)`. With the Activities preload for typed Site, the same L16 also names activities.gd. It calls _finish (2), _planar (2), _alive (2) and sites, and emits activities' own sluice_opened and sluice_closed signals.
- **Seam 3, pockets and interior** (980-1033 and 1408-1764). Fails with 1 L16 finding (spillway_scenery.gd, activity_view.gd, pocket_fog.gd and 1 more) and 2 L20 findings: `pocket_sim.gd:8 loads ...craft_prop_meshes.gd` and `pocket_sim.gd:42 loads ...spillway_scenery.gd`. activities.gd keeps both pairs. It also calls _finish 7 times, pay_table 2, stand_odds 1, _pay_scrap 1 and clear 2.
- **Seam 4, cache, wall, find and door** (1034-1286 and 2195-2280). Fails with 1 L16 finding and 5 L20 findings (craft_prop_meshes, sfx_bank, spillway_scenery, world_fx, world_fx_anchor). In a real move, sfx_bank and world_fx_anchor would be excused, because every use of them would leave activities.gd. craft_prop_meshes, spillway_scenery and world_fx would not: _finish, _build_interior and the pocket helpers keep them. The seam is also not pure drawing: it holds the wall-break and ram rules (_watch_wall, _refuse_ram, ram_bar, _slammed, _break_wall), so moving it to src/presentation is wrong, and it is tied to WORLD-05.

**What has to change first.** The seam can only leave once one of these is true:
- the ward and plate drawing is handed in from a script above world (game.gd:267-269 already hands world.activities three Callables), or
- activity_view.gd leaves the loop, or
- interact.gd, event_director.gd and surge_course.gd leave the loop, together with a way to reach Site and _finish that does not load activities.gd.

Each of these is a separate, larger unit, not a recheck.

**Files it would change.**
- (none)

**Searches it ran.**
- git -C probe diff --stat 6fe1e4a59 b248c795d -- each of activities.gd, activity_view.gd, craft_prop_meshes.gd, sketch-lint.mjs and sketch-lint.baseline.json. The first three: no change. sketch-lint.mjs: 1 line (c94de1b50, G33's movedBySplit fallback). Baseline: 6 L14 lines removed (projectile, ambient_life and work_machines, by T15).
- git log 6fe1e4a59..b248c795d on those files: 6c3135e41 and 7a834544d (T15), c94de1b50 and 21f66ec3e (G33). None touches activities.gd.
- git grep -n -P 'movedBySplit|splitExcused|L20' b248c795d -- scripts/sketch-lint.mjs: movedBySplit at 675, splitExcused at 689, and its only call at 741, inside baselineGrowth on the list of unmatched base entries.
- grep of the activities.gd baseline entries in sketch-lint.baseline.json: 9 L20 pairs from activities.gd, at lines 630-638, including craft_prop_meshes, spillway_scenery, sfx_bank, world_fx and world_fx_anchor. activity_view.gd has its own craft_prop_meshes pair at line 639. L16 lists both activities.gd and activity_view.gd, at lines 340-341.
- PropMeshes lines per function in activities.gd (awk over the tip file): _build_ward 7, _hang_glove 6, _dress_door 6, _build_plate 3, _show_plate 2, _greybox_cache 2, _chalk_tally 2, _build_interior 2, _solid 1, _mesh_cylinder 1, _mesh_box 1. That is 33 calls; 21 are outside the ward and plate code.
- Other presentation loads: SfxBank 3 (all in seam 4: _find_sound), WorldFxAnchor 2 (_seep_tell), WorldFx 4 (_found_patch_wire, _found, _finish), spillway_scenery by load() in _build_interior and _greybox_cache, set_dressing and park_props in _exit_tree, PaletteMaterials and BakeLook in setup.
- A python identifier scan of each seam's functions against activities.gd's top-level names (scratchpad/w11-seams.py). Yard: _finish 1, _planar 3, _alive 1. Relay and surge: _finish 2, _planar 2, _alive 2, sluice signals 3. Pockets: _finish 7, pay_table 2, _pay_scrap 1, stand_odds 1, clear 2. Cache, find and door: _finish 1, _solid 12, _mesh_box 10, _range_tree 4, PropMeshes 16.
- git grep -c -P for the yard function names outside activities.gd: stocktake_muster_test.gd 13, stocktake_yard_test.gd 9. For the relay and surge names: 11 files, several of them unrelated _on_world_fact hits. Activities.Site: greybox_eradication_test 1, w45_exploration_test 4.
- Lint runs on the scratch copy, at /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/w11lint, with `node scripts/sketch-lint.mjs --sketch core-loop --base HEAD`. Base: pass. Whole ward and plate seam: 1 L20 finding. The same with the baseline rewritten: BASELINE growth from 254 to 255. Yard: 1 L16 finding. Relay and surge, typed: 1 L16. Untyped: 1 L16. Pockets: 1 L16 and 2 L20. Cache: 1 L16 and 5 L20.
- The in-flight briefs (r46-c15, r47-b11, r48-v8, r48-k3, r48-d7, r48-t16): none names activities.gd or activity_view.gd. V8 edits src/presentation/craft_prop_meshes.gd in place, without moving it. git diff --name-only tip...origin/<branch> for the pushed C15, V8, B11 and D7 branches: 0 hits on activities.gd, activity_view.gd, craft_prop_meshes.gd or sketch-lint.mjs.

**Parts.**
- **Leave (recommendation).** No code change. The coordinator rewrites the WORLD-10 row in pool.tsv: rechecked on 4 December 2026 at b248c795d, after G33. The verdict stands, because G33's movedBySplit change only narrows root-level entries, and activities.gd keeps its craft_prop_meshes L20 pair, so splitExcused has no gone entry to match. Record the exact output: 'L20 list grew from 254 to 255 entries (new: src/world/wards_and_plates.gd -> src/presentation/craft_prop_meshes.gd)'. Also record that the other four seams each fail on the tip: yard on L16 through interact.gd; relay and surge on L16 through event_director.gd, interact.gd and surge_course.gd; pockets on L16 and 2 L20; cache, find and door on L16 and 5 L20, and it holds the wall-break rules. Each of them also calls _finish and is typed on the inner class Site.
- **Close LEAD-282.** Mark LEAD-282 done by W11 in pool.tsv: the recheck it asked for has been run. Add a W11 row to units.tsv with status left, then run node scripts/structure-sweep.mjs --write. Do not edit world.md, which is a survey page, or any page listed in scripts/ci/dated-records.json.
- **Precondition for a future unit (not this round).** Name what must come first. Either game.gd hands in the ward and plate drawing (game.gd:267-269 already hands world.activities three Callables), or activity_view.gd leaves the 100-file loop. For seams 2 and 5: interact.gd, event_director.gd and surge_course.gd leave the loop, and Site and _finish get an owner that the new file can load without loading activities.gd.

**Left, with reasons.**
- The whole ward and plate seam, moved to src/world/wards_and_plates.gd: fails L20 (one new pair: wards_and_plates.gd -> craft_prop_meshes.gd). G33 did not change this.
- W10's fallback (rules out, drawing left in activities.gd behind a Callable): still about +26 lines net and the concept split across two files. Nothing about it changed since W10, so it remains a leave by the sweep's least-code rule.
- Seam 2, stocktake yard and muster: L16 through interact.gd (Interact.luck_seed in _yard_pay and _relay_miniboss); also typed on Activities.Site and calls _finish.
- Seam 3, pockets and interior: L16, plus L20 for craft_prop_meshes and spillway_scenery; calls _finish 7 times, pay_table, stand_odds and _pay_scrap.
- Seam 4, cache, wall, find and door: L16 and 5 L20, 3 of which cannot be excused because activities.gd keeps those loads; it also holds the wall and ram rules, not only drawing, and is tied to WORLD-05.
- Seam 5, hold-the-relay and surge: L16 through event_director.gd, interact.gd and surge_course.gd, even with Site left untyped; it calls _finish and emits activities' sluice signals.

**Done looks like.** No code change; the coordinator updates the records. The WORLD-10 row in pool.tsv records the recheck at b248c795d, with the exact L20 baseline-growth output and the reason each of seams 2 to 5 fails. LEAD-282 is marked done by W11. units.tsv has a W11 row with status left, and node scripts/structure-sweep.mjs --write is clean. No page in scripts/ci/dated-records.json is edited.

**Focused tests.**
- None for code, since nothing changes. For the record edit: npm run check:docs, which also runs the structure-sweep status check, and npm run check:project.

**Risks.**
- In each of the four seam simulations the old preload lines stayed in activities.gd. That would wrongly flag sfx_bank and world_fx_anchor for seam 4 if they moved for real. I allowed for this by reasoning: in a real move those two would be excused, but craft_prop_meshes, spillway_scenery and world_fx would not, and L16 fails anyway. The verdict holds either way.
- The seam simulations were judged by the lint graph only. They are not working GDScript (activities.gd keeps dangling calls), so they prove only what lint would say about the load set. That is all this question needs.

**Not settled.**
- I did not scope a hand-in design from game.gd (the drawing moved to src/presentation, three Callables into the rules file) for size or value. It adds wiring, and by the sweep's rule it probably needs its own scope.
- File-level overlap with the other four candidates: none, since W11 changes no code. If T17 (LEAD-279) registers resets for activities.gd's L14 statics (_find_wet, _interior_block, _parts, _shared_graphs, _wall), it may edit activities.gd or test_batch_driver.gd. That does not conflict with this leave, but any future WORLD-10 code unit should land after T17. E5 (run_state.gd), G35 (the pre-push hook and its tests) and V9 (w50_asset_hooks.gd, world_reach_ins_case.gd) share no file with WORLD-10.
- Scratch evidence: /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/w11lint, a full copy of the tip with its own git. It still holds the whole ward and plate simulation and the rewritten baseline as uncommitted changes. The base lint output is in /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/w11-base.out. The simulation scripts are /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/w11-sim.py and /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/w11-seams.py. The other seam outputs are quoted above and were not saved to files.
- I did not run Godot; nothing here needed a run.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- scripts/structure-sweep.mjs check(), run by npm run check:docs through scripts/check-docs.mjs (checkSweep). It allows only these unit stages: UNIT_STAGES = ["landed", "in review", "with writer"]. A unit that is not "with writer" must also give a numeric pull request. So the planned units.tsv row 'W11 ... status left' fails twice: 'unit W11 has stage "left"' and 'is "left" and names no pull request number'.
- The same check allows only these pool statuses: POOL_STATUSES = ["landed", "in flight", "open", "closed", "waits on Andrew"]. There is no "done". If LEAD-282 names W11 in its unit column and W11 has not landed, the row must be "in flight". If it is "landed", W11 must be landed with a PR number. A leave has neither, so 'Mark LEAD-282 done by W11' cannot pass.
- NEEDS_REASON = ["closed", "waits on Andrew"]: a closed row must be named in project-guide/handoff/STRUCTURE-SWEEP.md outside the generated blocks. The scope never mentions STRUCTURE-SWEEP.md, but that page already has the bullet '**WORLD-10 stays open** (4 December 2026). Unit W10 was scoped and left ...' under 'Decisions Andrew can overturn', and it is where every closed lead gets its reason (LEAD-143, LEAD-247, LEAD-259 and others).
- LINE_CITATION (/\blines? [0-9]+|\.[a-z]{2,4}:[0-9]+|#L[0-9]+/i) is applied to every line of STRUCTURE-SWEEP.md and to every LEAD- finding. The scope's suggested wording includes 'game.gd:267-269' and 'lines 2482-2639', which would fail the check if copied into the page or the LEAD-282 row.
- Not a caller but a missed coupling: _show_plate writes the shared static cache _parts["plate_glow"] (git grep finds the line in _show_plate). _solid uses the same _parts cache. So the ward and plate code also shares an L14 static with code that stays. This matters for any future WORLD-10 code unit and for T17, which handles statics a test can see leak.

**Claims in the scope that are wrong.**
- Part 'Close LEAD-282': 'Mark LEAD-282 done by W11' and 'Add a W11 row to units.tsv with status left' both fail npm run check:docs, as listed above. W10, the precedent leave, has no units.tsv row: units.tsv holds W1 to W9 only, and W10 was recorded as pool text plus a STRUCTURE-SWEEP.md bullet. A leave follows the same pattern. LEAD-282 gets status "closed" with an empty unit column and finding text ending 'Closed 4 December 2026: ...', like LEAD-11 and LEAD-259.
- 'focused_tests: npm run check:docs, which also runs the structure-sweep status check' is right, but the plan as written would turn it red.
- Small slip: activities.gd has 34 PropMeshes lines, the preload plus 33 call lines. The split the scope gives (21 outside the ward and plate code, in _build_interior 2, _greybox_cache 2, _dress_door 6, _chalk_tally 2, _hang_glove 6, _solid 1, _mesh_box 1 and _mesh_cylinder 1) checks out when counted by line number (993 to 1325, against ward and plate 2509 to 2575). The verdict does not change.

**Overlap with the unit in flight.**
- No source file is shared. None of the six in-flight branches (C15, B11, V8, K3, D7, T16) touches activities.gd, activity_view.gd, sketch-lint.mjs or the baseline. V8 edits craft_prop_meshes.gd in place, which does not affect this verdict.
- Shared at the record level: the coordinator's record edits (pool.tsv, STRUCTURE-SWEEP.md, with --write regenerating its counts and rounds blocks) are made for every unit that lands. The coordinator applies them one at a time on entropy/records, so they cause no conflict as long as --write is rerun after each.
- Among this round's candidates: T17 (LEAD-279, statics a test can see) may register resets for activities.gd's L14 statics (_parts, _interior_block and others) in tools/test_batch_driver.gd or in activities.gd. W11 is a records-only leave, so there is no conflict. Any future WORLD-10 code unit should land after T17. E5 (run_state.gd), G35 (pre-push hook) and V9 (w50_asset_hooks.gd, reach guard) share no file.

**The plan the check recommends.** Keep the leave verdict, because the code analysis holds. I re-read movedBySplit and splitExcused at b248c795d. splitExcused only matches unmatched (gone) base entries. activities.gd keeps 21 PropMeshes call lines outside the ward and plate code, so its 'activities.gd -> craft_prop_meshes.gd' pair is never gone. G33's one-line change (c94de1b50, fallback `?? was[at]`) only narrows root-level entries. Moving the seam into src/presentation does not help either: activities.gd would then load a new presentation file, which is a new L20 pair with no gone entry to match.

Fix the records plan so it passes check:docs:
(1) pool.tsv, WORLD-10: keep status "open" and append one sentence. Suggested text: 'Checked again on 4 December 2026 at `b248c795d`, after unit G33: unchanged, since `activities.gd` keeps its own `craft_prop_meshes.gd` load, so lint has no gone entry to count the new file against; the list grew from 254 to 255 L20 entries. The other four seams fail too: the stocktake yard and the relay and surge join the loop through `interact.gd` (and `event_director.gd`, `surge_course.gd`); the pockets and the cache, wall, find and door seams add L16 and L20 findings; all call `_finish` and are typed on `Site`.' Use no line numbers.
(2) pool.tsv, LEAD-282: set status "closed" with the unit column empty, and append 'Closed 4 December 2026: the recheck was run; see WORLD-10.'
(3) STRUCTURE-SWEEP.md: amend the existing '**WORLD-10 stays open** (4 December 2026)' bullet in place rather than adding a second one. Name LEAD-282 in it as closed, and state the precondition by name, without file:line citations: 'game.gd hands the ward and plate drawing to activities as it already hands room_sites, door_sites and settle', or activity_view.gd leaves the loop.
(4) No units.tsv row.
(5) Run node scripts/structure-sweep.mjs --write, then npm run check:docs and npm run check:project. world.md is frozen in scripts/ci/dated-records.json; do not touch it.

**What the brief must carry.**
- Do not add a units.tsv row for W11. Valid stages are only landed, in review and with writer, and anything except with writer needs a PR number. W10's leave has no row either.
- LEAD-282 becomes status "closed" with an empty unit column, not "done". Its reason must be named in STRUCTURE-SWEEP.md outside the generated blocks (NEEDS_REASON). Fold it into the existing '**WORLD-10 stays open** (4 December 2026)' bullet under 'Decisions Andrew can overturn' (one home per fact).
- No line citations in the STRUCTURE-SWEEP.md text or the LEAD-282 row. The check refuses 'lines N', '.gd:N' and '#LN'. Write 'game.gd hands activities room_sites, door_sites and settle' instead of 'game.gd:267-269'. Name functions, not 'lines 2482-2639'.
- Record in the WORLD-10 text that the ward and plate code shares the static _parts cache (the "plate_glow" key in _show_plate) with _solid, so a future split also needs an owner for that cache. Any future WORLD-10 code unit lands after T17.
- Run node scripts/structure-sweep.mjs --write after the edits, then npm run check:docs and npm run check:project. Do not edit structure-sweep/world.md, which is frozen in scripts/ci/dated-records.json.
- Searches I ran at b248c795d. scripts/sketch-lint.mjs: movedBySplit and splitExcused bodies read, and `git show c94de1b50` is a 1-line diff. activities.gd: 2639 lines and 34 PropMeshes lines (1 preload, 21 outside the ward and plate code, 12 in it). `git grep -c -P 'LEAD-282|WORLD-10\b'`: STRUCTURE-SWEEP.md 2, pool.tsv 3, units.tsv 1 (W3's notes) and world.md 4, which is frozen. Code, tests and tools pin neither id, and no test or scene names the ward and plate code.
