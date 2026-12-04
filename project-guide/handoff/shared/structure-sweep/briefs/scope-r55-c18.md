# Scope of unit C18, round 55

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C18: string reaches into private members outside combat. Proposed slice: LEAD-326 only (make the six arena socket group names visible to the group-name guard). Leave LEAD-270 and LEAD-59 open, with the reasons below.

**Why.** Of the three leads, only LEAD-326 has a fix that is small, complete on its own, testable and safe. The full C18 job would rename a private static used by 35 scripts, and that rename can collide with sha pins and with K9.

LEAD-326 (src/experimental/arena_chunk_socket.gd): GROUP_BY_KIND holds six group names inline as literals. The guard in tests/unit/world_constants_case.gd (GROUP_CONSTANT, "no two *GROUP constants hold the same group name, in one script or two, and none holds a Groups value") only captures `const <X>GROUP := "<name>"` declarations, and RAW_GROUP_CALL only flags a literal inside the call. So `is_in_group(GROUP_BY_KIND[kind])` (line 344) passes both checks and the six names are never seen. Moving each name into a `*_GROUP` constant, with GROUP_BY_KIND pointing at those constants, puts all six under the existing uniqueness check. The dictionary values stay identical, so behaviour cannot change. I tried the edit on a scratch copy: sketch-lint passed with 0 findings and an unchanged baseline, and a node emulation of the GROUP_CONSTANT regex captured all six socket names (23 names in src) with no duplicates.

LEAD-270 (bake_warm.gd:329 `item.call("_parts")`): leave it. The owner offers no public call. A fix means renaming `static func _parts()` in 35 definers: 31 in src/combat and 4 in src/world (bet_crate, ambush_altar, rescue_site, cracked_cache). That moves about 39 internal callers, plus crew_fitter.gd:220, roster_dig.gd:63 (which also does `has_method("_parts")` and the direct `script_res._parts()`), bake_warm, nine test files, the begins_with skip in enemy_ramp_flipper_asset_test.gd:106, and the "roster_dig.gd:_parts" entry in tests/unit/combat_helper_owners_case.gd:24.
- The obvious name `parts` is a poor choice: those 35 files bind 43 local `parts` variables or loop names that would shadow it.
- About 14 asset tests sha-pin kit source text. I did not settle whether their pinned regions contain the `_parts` text, and the sweep rules forbid re-pinning.
- The rename also touches chaser.gd, line_cutter.gd, prop_crew.gd and combat_helper_owners_case.gd, which K9 (LEAD-338/LEAD-340) owns this round.
- The cheap workaround, `item._parts()` without the string, would only hide the reach from the guard.
- It belongs to a dedicated combat-kit unit (with LEAD-307) after K9 lands.

LEAD-59 (tools/fx_capture.gd, not src/dev): leave it. The 20 reaches (vfx._bursts ×9, vfx._fx.values() ×4, vfx._glyphs ×3, vfx._draw_glyph ×1, vfx.kill_mark._slots ×1, kill_mark._draw ×1) are direct, not string, reaches, so the STRING_REACH guard (src only) would never see them. A fix needs new Vfx/KillMark hold-and-release calls. No test runs fx_capture: it waits on RenderingServer.frame_post_draw, which hangs headless, so behaviour could only be checked by a real-renderer PNG sha comparison on the Mac. The nearest existing public call, Vfx.clear(), also resets Density, pops, trails, hero_fx and heft_class, so swapping it in could change later shots. K5 already weighed this and left it.

**Files it would change.**
- sketches/core-loop/src/experimental/arena_chunk_socket.gd
- scripts/sketch-lint.baseline.json (regenerate with the tool only if it changes; my scratch lint run left it unchanged)

**Searches it ran.**
- git grep -n -P 'GROUP_BY_KIND' <tip> -- . : 4 hits, 3 in arena_chunk_socket.gd (declaration line 22, loop line 343, is_in_group line 344) and 1 in pool.tsv; nothing in src outside the file, nor in tests or tools
- git grep -n -P 'socket_(traversal_rail|jump_pad|harpoon_anchor|setpiece_trigger|cover_slot|sightline_landmark)' <tip> -- . (excluding the file): only .tscn group lists under src/experimental (e.g. compactor_canyon_chunk.tscn:367) and the blueprint table in design-v3/experimental/VERTICAL-BIOMES-SETPIECES-BLUEPRINT.md:63-68; no .gd file
- git grep -n -P '"socket_|"arena_socket"' <tip> -- 'sketches/core-loop/*.gd': no other *GROUP constant holds a socket_ name (the other hits are node names and meta keys)
- node emulation of world_constants_case GROUP_CONSTANT over the edited scratch src: 23 names, the 6 socket names captured, duplicates []
- node scripts/sketch-lint.mjs --sketch core-loop on the edited scratch copy: 'sketch-lint pass: 0 findings', baseline entries unchanged
- git grep -n -P '(?:is_in_group|add_to_group|get_nodes_in_group|get_first_node_in_group)\((?!\s*(?:Groups\.|[\w.]*GROUP\b))' <tip> -- sketches/core-loop/src : 6 files (attack_budget.gd 18, flail.gd 2, combat.gd 1, grapple_mutations.gd 1, splitter.gd 1, arena_chunk_socket.gd 1)
- git grep -n -P 'static func _parts' <tip> -- sketches/core-loop : 38 lines = 35 definers (31 src/combat, 4 src/world) + dev_fight _parts_rows + enemy_motion _parts_of + one test text match
- git grep -n -P '[A-Z]\w*\._parts\(|\.call\("_parts"\)|has_method\("_parts"\)' <tip> -- sketches/core-loop : external callers are crew_fitter.gd:220, roster_dig.gd:63, rescue_site.gd:63, bake_warm.gd:329, and tests bake_warm_test (2), enemies_bughunt_test, enemy_lamp_swarm_asset_test, fub_anchor_reel_test (2), fub_ramp_flash_test (2), rescue_cage_asset_test, test_batch_reset_test; device_props_asset_test.gd:117,274 call script._parts() too
- local `parts` bindings in the 35 definers (var/for/param named parts): 43
- git grep -l -P 'sha256_text|sha256_buffer' <tip> -- sketches/core-loop/tests : 29 files, about 14 of them pin kit or device source text
- grep -n -E '\._[a-z]|"_[a-z]' tools/fx_capture.gd : 20 private reaches, lines 158-220
- git grep -n -P 'fx_capture' <tip> (non-md, other than itself): only a comment in tests/kill_look_test.gd:7 and tools/spillway_fx_capture.gd; no test runs it

**Parts.**
- **Name the six socket groups as *_GROUP constants.** In sketches/core-loop/src/experimental/arena_chunk_socket.gd, replace the six inline &"socket_*" values of GROUP_BY_KIND (lines 22-29) with six top-level constants: TRAVERSAL_RAIL_GROUP := &"socket_traversal_rail", JUMP_PAD_GROUP := &"socket_jump_pad", HARPOON_ANCHOR_GROUP := &"socket_harpoon_anchor", SETPIECE_TRIGGER_GROUP := &"socket_setpiece_trigger", COVER_SLOT_GROUP := &"socket_cover_slot", SIGHTLINE_LANDMARK_GROUP := &"socket_sightline_landmark". GROUP_BY_KIND then maps each SOCKET_* kind to its constant. _resolve_socket_kind (lines 338-346) stays as written. Values, dictionary order and StringName type are unchanged, so lookups are identical. No caller moves: nothing outside the file reads GROUP_BY_KIND or the names. Add no comment.
- **Guard.** No test edit. The existing GROUP_CONSTANT capture and the check 'no two *GROUP constants hold the same group name, in one script or two, and none holds a Groups value' in tests/unit/world_constants_case.gd (_raw_groups_and_layers, run by tests/unit_suite_test.gd) now see all six names. 'scan control: src scripts declare their own *GROUP constants' (>= 15) still holds: 23 names after the change. To show the guard now bites, the writer should locally (not committed) set one socket constant to a name another *GROUP constant holds, or to a Groups value such as "enemy", watch unit_suite_test fail, then revert. The PR text should say this was done.

**Left, with reasons.**
- LEAD-270 (bake_warm.gd:329 item.call("_parts")): leave open, and record in the pool that the fix is a 35-definer rename of the kits' static `_parts`. The name cannot be `parts`: 43 local bindings would shadow it. `model_parts` is taken by tools/model_render_check.gd and `kit_parts` by companion_body.gd; `cached_parts` has no collisions. The callers to move are crew_fitter, roster_dig (both the has_method string and the direct call), bake_warm, nine tests, the skip text in enemy_ramp_flipper_asset_test.gd:106 and combat_helper_owners_case.gd:24. The guard then drops the bake_warm.gd and roster_dig.gd entries from world_reach_ins_case's per-file map. Schedule it as a combat-kit unit with LEAD-307, after K9 lands (they share chaser.gd, line_cutter.gd, prop_crew.gd and combat_helper_owners_case.gd), and first check that no pinned sha region in the ~14 asset tests contains `_parts`.
- LEAD-59 (tools/fx_capture.gd, 20 direct private reaches into vfx.gd and kill_mark.gd): leave open. These are not string reaches, so no src guard applies. Any public hold/release API on Vfx and KillMark would serve this one dev tool. No headless test can run the tool, so a change could only be proven by comparing PNG shas from the real renderer on the Mac before and after. K5 weighed it and left it. If someone takes it later, the smallest slice is a single `Vfx.particles() -> Array` replacing the four `_fx.values()` + `_bursts` loop pairs in _moment_shot. The glyph and kill_mark freezes still need hold calls.
- attack_budget.gd's four group constants (ATTACKING, WAITING, ALLY_ATTACKING, ALLY_WAITING, lines 10-20) and the group calls in flail.gd, grapple_mutations.gd, splitter.gd and combat.gd:4281 pass names the GROUP_CONSTANT guard cannot see either: same gap as LEAD-326, but in src/combat. Propose a new lead; not this unit.

**Done looks like.** arena_chunk_socket.gd declares six `*_GROUP` constants holding the socket group names, and GROUP_BY_KIND maps each SOCKET_* kind to them with the same values. No `&"socket_*"` group literal remains inside the dictionary, and nothing else in the tree changed except a regenerated lint baseline if the tool changes it. The plain `npm run sketch:fast -- --base origin/entropy/gate` is green, including unit_suite_test (world_constants_case) and the five tests that preload arena_chunk_socket.gd. `npm run sketch:lint` passes. The PR text records the local guard bite and notes that LEAD-270 and LEAD-59 were left, with the reasons.

**Focused tests.**
- tests/unit_suite_test.gd (runs tests/unit/world_constants_case.gd)
- tests/experimental_cross_pillar_test.gd
- tests/experimental_monte_carlo_physics_test.gd
- tests/experimental_vertical_setpieces_test.gd
- tests/slice3_highdraft_mind_perf_test.gd
- tests/step5_smelter_setpiece_craft_test.gd
- one plain npm run sketch:fast -- --base origin/entropy/gate (picks all of the above through the changed src file and the G12 source_scan folder scanners)

**Risks.**
- The slice is very small (one file, about 12 changed lines). The Gate may prefer to fold it into G44, which is also guard work and as far as I can tell shares no file with it, rather than spend a writer session and a review on it.
- slice3_highdraft_mind_perf_test is a perf test and may be slow or noisy in sketch:fast; a red there should be rerun alone and compared with the base before anyone calls it this unit's fault.
- If the Gate takes LEAD-270 anyway, it will touch src/combat files and combat_helper_owners_case.gd that K9 edits this round, and it may hit sha pins it is not allowed to re-pin.

**Not settled.**
- Did not run Godot, so the edited copy has not run the real world_constants_case and the five socket tests. The node emulation of the guard regex and the scratch sketch-lint run are the evidence.
- For LEAD-270, did not settle whether any sha-pinned region in the ~14 asset tests (for example device_props_asset_test SOURCE_PINS tails, the vault setup-to-_build_visual region, the swarm_remnant logic before _build_body) contains `_parts` text. This decides whether the rename is possible at all under the no-re-pin rule.
- Did not confirm by running Godot that a local `parts` raises SHADOWED_VARIABLE against a same-class static function named `parts`. I avoided the name on that assumption.
- Overlap: the proposed slice touches only src/experimental/arena_chunk_socket.gd. No overlap with K8 (warden files), B12 (bot files), K9 (src/combat contact lists, audio.gd, combat_helper_owners_case.gd), T23 (tests, e.g. camp_station_keys_test.gd), or D10 (design-v3 pages). G44's exact files were not visible to me; if G44 edits tests/unit/world_constants_case.gd there is still no conflict, since this slice does not edit that file. Landing order does not matter; if folded into G44, land it with G44.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- sketches/core-loop/src/experimental/dynamic_setpieces.gd:8 preloads arena_chunk_socket.gd and calls ChunkSockets.discover_sockets at line 112, which runs _resolve_socket_kind. It reads none of the group names, so it needs no edit. The scout's search list did not name it.
- Tests that reach discover_sockets through DynamicSetpieces or live_run_bridge and are missing from the focused list: tests/experimental_live_game_test.gd, tests/experimental_worlds23_and_bridge_test.gd and tests/unit/experimental_shared_numbers_case.gd (which runs inside unit_suite_test). live_run_bridge.gd is preloaded by src/game.gd.
- The six names also sit in 54 scene group entries: 18 each in src/experimental/compactor_canyon_chunk.tscn, orbital_graveyard_chunk.tscn and smelter_crane_chunk.tscn. They stay as they are, because the plan keeps the values byte for byte. No test or tool scans .tscn group lists against *GROUP constants: git grep -P 'groups=' over tests, tools and scripts found only Blender Python variables.

**Claims in the scope that are wrong.**
- Not wrong, but it overstates what the tests prove. The scope presents the five preloading tests as coverage, yet no test reaches the group branch of _resolve_socket_kind. I parsed all three chunk scenes: 54 of 54 markers in socket_* groups also carry metadata/socket_kind, with a value that matches the group. The meta branch therefore returns first every time, so a typo in a moved group name would pass every test. The GROUP_CONSTANT check catches only a duplicate or a Groups value, not a misspelling.
- The scope says one plain sketch:fast 'picks all of the above through the changed src file'. That is unverified for tests that reach the file only through dynamic_setpieces.gd. The writer should confirm the pick with --dry-run, or add those tests explicitly.

**Overlap with the unit in flight.**
- None at the file level. The slice changes only src/experimental/arena_chunk_socket.gd. K8 owns the Warden files, and B12 owns the bot driver, bot tree picks, bot_run, self_play, alpha_capture, tree_bot and late_offer tests and gates-lib.test.mjs; neither touches it. Among this round's candidates, K9 works in src/combat, audio.gd and combat_helper_owners_case.gd, D10 in the design-v3 stage pages and the swarm Warden page, T23 in tests, and G44 in lint, test-walk and citation tooling; none touches the file. This slice does not edit tests/unit/world_constants_case.gd, so G44 or T23 editing that file would still not conflict. Landing order does not matter. If the Gate folds the slice into G44 to save a writer session and a review, it lands with G44.
- LEAD-270, which the scout correctly leaves open, would overlap K9 (chaser.gd, line_cutter.gd, prop_crew.gd and combat_helper_owners_case.gd), so it must wait until K9 lands.

**The plan the check recommends.** Deleting the group fallback would leave less code. Remove lines 343 to 345 of _resolve_socket_kind and all of GROUP_BY_KIND, about 11 lines in all. For tracked content nothing would change, because every socket marker resolves through its metadata first. STRUCTURE-SWEEP.md writer rule 4 forbids it, though: a unit may delete only the code it replaced, and anything else that looks dead goes into the report as a delete candidate. The blueprint (design-v3/experimental/VERTICAL-BIOMES-SETPIECES-BLUEPRINT.md section 3.1) also describes the groups as part of the authoring contract. So the scout's rename-into-constants plan is the right plan under the rules. The writer should list the group fallback and the unread "arena_socket" group (no .gd reads it) as delete candidates in the report. I spot-checked the scout's numbers and they hold: GROUP_CONSTANT currently captures 17 names in src, so 23 after the change, and no capture shares a name with the six socket names ("harpoon_anchor" is not "socket_harpoon_anchor"). Groups holds 11 values, none of them socket_*. LEAD-270 has 35 `static func _parts(` definers, and the only string reaches are bake_warm.gd:329, roster_dig.gd:63 (has_method) and bake_warm_test.gd lines 101 and 112. Agree with leaving LEAD-270 and LEAD-59 open.

**What the brief must carry.**
- No test reaches the group branch of _resolve_socket_kind: all 54 socket markers in the three chunk scenes carry matching socket_kind metadata, so a misspelt group value would pass every test. Before committing, the writer proves value equality mechanically. Options: a one-off Godot -s probe (HOME set to a scratch folder) that prints GROUP_BY_KIND on the base and on the branch, with the two outputs identical; or a diff showing each literal moved unchanged. The PR text says which method was used.
- Add tests/experimental_live_game_test.gd and tests/experimental_worlds23_and_bridge_test.gd to the focused tests (tests/unit/experimental_shared_numbers_case.gd runs inside unit_suite_test). Confirm with `npm run sketch:fast -- --dry-run` that the plain pick includes them; if not, pass them explicitly in the same invocation.
- Constant names: TRAVERSAL_RAIL_GROUP, JUMP_PAD_GROUP, HARPOON_ANCHOR_GROUP, SETPIECE_TRIGGER_GROUP, COVER_SLOT_GROUP, SIGHTLINE_LANDMARK_GROUP, written as `const X := &"socket_..."` on one line each. That form matches GROUP_CONSTANT (SourceScan.DECLARATION + const + ASSIGN + &?"..."). Keep the StringName prefix and the dictionary order. Do not touch the .tscn group lists or the blueprint page.
- Writer rule 4: do not delete the group fallback or GROUP_BY_KIND even though no tracked scene needs them. List them, with the unread "arena_socket" scene group, as delete candidates in the report.
- The writer does not edit pool.tsv, units.tsv or STRUCTURE-SWEEP.md, and never touches project-guide/handoff/shared/structure-sweep/experimental-dev.md (it is in scripts/ci/dated-records.json). The Gate records LEAD-326 as landed, plus the scout's notes on LEAD-270 (rename target `cached_parts`, wait for K9, check the sha pins first) and LEAD-59.
- Keep the scout's guard-bite step. Locally, uncommitted, set one socket constant to "enemy" (a Groups value) or to "harpoon_anchor" (Augments' existing group), watch unit_suite_test fail the 'no two *GROUP constants hold the same group name' check, revert, and record this in the PR text.
- Base commit b377713bb0ef16ddaa2a0b5758ea6e5c76e07cfd; the writer confirms it with git rev-parse HEAD before the first write. Regenerate scripts/sketch-lint.baseline.json with the tool only if it changes (the scout's scratch lint run found 0 findings and no baseline change).
