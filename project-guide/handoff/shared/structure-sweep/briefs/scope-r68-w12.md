# Scope of unit W12, round 68

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** W12: The park anchor field lives in its own file (lead WORLD-11)

**Why.** Verdict: leave it this round. Close WORLD-11 as "leave", or park it behind a prerequisite. At tip 1e927c66f the anchor code is tied to the rest of park_recipes.gd in both directions, and every clean split runs into a rule.

How the anchor code is tied in. I ran a seam script over the moved set: anchor_posts, field_posts, _stand_neighbours, _stand_room, _room, is_anchor_field, anchor_paths, anchor_kit_ready, _add_shape, place_anchor_field, anchor_post_cells, _post_view, _reset, _anchor_lod_mesh, _lod_tri, anchor_source_color, anchor_variant/turn/quarters, anchor_fit_table, anchor_fit_boxes, anchor_hulls, band_hull, _tri_spans, _farthest_points, anchor_draws, _anchor_mesh and _anchor_read. That set is about 530 lines plus about 30 lines of constants and static state.
- Inside the block, three functions use park_recipes code. place_anchor_field calls _node, collider_body and tag_cover. anchor_posts calls in_clear and _v2.
- The block also uses 4 park_recipes constants (GREYBOX, GLB_DIR, GREYBOX_TINT, COL_SUFFIX) and the RecipeProps preload (META_FADE in _post_view, is_slot_role/slot_material in _anchor_read).
- In the other direction, park_recipes calls the block from place_row (is_anchor_field, place_anchor_field), place (place_anchor_field), stands_in (anchor_kit_ready, ANCHOR_KITS), row_paths (anchor_paths, ANCHOR_KITS) and Placer._work_posts (field_posts).

So any new park_anchors.gd that holds the whole block runs into one of these:
- (a) It preloads park_recipes.gd and forms a new 2-file loop, which L16 fails.
- (b) It preloads src/presentation/recipe_props.gd, a new world-to-presentation load. L20's message says never to list such a pair, and the existing pair "park_recipes.gd -> recipe_props.gd" is old debt in the baseline.
- (c) It takes callables or extra parameters for the node helpers, the mesh and material read, in_clear and the fade meta key. That is a knob that only one caller needs, which the writer rules forbid.

The only shape that obeys L16, L20 and the no-knob rule keeps place_anchor_field, _post_view, _anchor_mesh, _anchor_read, anchor_hulls (it needs the mesh read), anchor_posts (it needs in_clear), is_anchor_field and anchor_paths (they need GREYBOX and GLB_DIR) in park_recipes. What could move is about 200 lines of leftovers (variant/turn/quarters, fit table, draws, post cells, band_hull and its helpers, the constants). The anchor field would then sit in two files, which is worse than now. The other option is to move the private _room and _stand_* helpers out and make them public, which widens the interface.

What a split would buy, measured:
- park_recipes.gd: 1,956 lines, 92 commits ever.
- Commits that changed anchor lines: 27 ever. Only one was feature work since 31 October: a8ad52fd9 on 27 November, 23 lines, the dense-field cell batching. Nothing since 28 November.
- Test selection: today a change to park_recipes.gd picks the 52 top-level tests that name it. A change confined to a park_anchors.gd would pick about 17 that name it; the second hop through park_recipes.gd is skipped because 52 is over HUB_TESTS = 25. So about 35 fewer tests per anchor-only edit, at roughly one such edit every 5 weeks. The tests dropped are the whole-park builds that exercise anchors through place_row. That is lost coverage, not only saved time.

Cost: about 27 files —
- 4 in src: park_recipes, bowl_approach, perch_points, camp_hub (band_hull)
- 2 tools: traversal_line, seat_probe
- 17 tests
- tools/test_batch_driver.gd
- scripts/sketch-lint.baseline.json: 3 L14 keys, a file held for C34
- possibly registry.d/park_anchors.json plus the generated registry.json (15 loader strings each)

Two of those overlap other units: the driver and the baseline with C35, and the baseline with C34.

What would change the verdict: first, a unit that moves the fade meta key and the slot-material lookup that park_recipes takes from RecipeProps down to a layer below world (it clears the old L20 pair). Second, a decision on where the keep-clear zones (clear_zones, in_clear, spans_park) live. With both done, a full move with a 5-line place_anchor_field left in park_recipes (node, body, tag_cover) becomes clean.

**Files it would change.**
- (none)

**Searches it ran.**
- git -C probe show TIP:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -n -P 'WORLD-11|W12' -> 1 lead row (line 32: WORLD-11, open, recheck at 9f53f677b: 1,956 lines, 4 shared outside helpers, no loop through activities.gd) plus 4 LEAD rows that cite an earlier W12 (LEAD-297/298/314/322, all landed, unrelated)
- git show TIP:.../park_recipes.gd | wc -l -> 1956; outline grep '^(func|static func|const|...)' -> anchor constants at 122-159, block at 1066-1690 with the cover/collider helpers (collider_shapes, _chain, shape_aabb, cover_height, cover_kind_of, tag_cover, cover_kind at 1211-1305) mixed in
- perl seam script over that file (scratchpad seam.pl): functions outside the block used by it = _node, collider_body, tag_cover (place_anchor_field), in_clear, _v2 (anchor_posts); constants and preloads = GREYBOX, GLB_DIR, GREYBOX_TINT, COL_SUFFIX, PhysicsLayers, RecipeProps; block functions used by the rest = place_anchor_field (place, place_row), is_anchor_field (place_row), anchor_kit_ready (stands_in), anchor_paths (row_paths), plus Placer -> Self.field_posts and ANCHOR_KITS/ANCHOR_PITCH_M at 1694/1729/1746
- git grep -n -P '\b(anchor_posts|field_posts|is_anchor_field|anchor_paths|anchor_kit_ready|place_anchor_field|anchor_post_cells|_anchor_lod_mesh|anchor_source_color|anchor_variant|anchor_turn|anchor_quarters|anchor_fit_table|anchor_fit_boxes|anchor_hulls|band_hull|anchor_draws|_anchor_mesh|_anchor_read|ANCHOR_[A-Z_]+|NATURAL_STANDS|_anchor_lod_cache|_anchor_fit|_anchor_hull[a-z_]*|_stand_neighbours|_stand_room|_tri_spans|_farthest_points|_post_view|_lod_tri)\b' TIP -- sketches/core-loop scripts ':!.../park_recipes.gd' -> 259 lines in 78 files; after dropping same-named constants that are not anchor-field code (Augments.ANCHOR_GROUP, Consumables.ANCHOR_FLARE, Tuning.ANCHOR_MIN_ROPE, ParkGraph.ANCHOR_MIN_DOOR_NODES, set_dressing/line_view/world_fx consts), real callers are src 3 (bowl_approach.gd:151 field_posts, perch_points.gd:16 field_posts, camp_hub.gd:624 band_hull), tools 2 (traversal_line.gd 545-549, seat_probe.gd:48), tests 17 (park_anchors_test, park_anchor_stand_test, park_field_posts_test, park_anchor_span_test, park_park_crown_test, park_park_dam_test, park_place_test, traversal_measure_test, invisible_walls_test, flume_post_walls_test, park_anchor_corner_probe_test, world_lod_and_boss_regression_test, slice3_highdraft_mind_perf_test, bowl_approach_test, destructibles_world1_test, park_regions_test, stocktake_yard_test), registry.d/park_anchors.json 15 loader strings, scripts/sketch-lint.baseline.json 2 lines of 3 L14 keys
- git grep -n -P '\b(clear_zones|in_clear|spans_park|LANDMARK|DROP_IN|ROUTE_LANE_HALF_M)\b' outside park_recipes -> in_clear/clear_zones also used by presentation/park_props.gd:235,1077, world/perch_points.gd (5), tools/matchup_lab.gd:1399, tests/support/park_ground.gd:37 and about 14 tests: the keep-clear zones are shared, not anchor-only
- git grep -l -P 'park/park_recipes\.gd' TIP -- src tools tests -> 11 src, 14 tools, 55 under tests (52 top-level *_test.gd); activities.gd is not among the src loaders (loop through activities.gd confirmed gone)
- git show TIP:scripts/sketch-lint.baseline.json | grep -n park_recipes -> L14 keys :_anchor_fit, :_anchor_fit_read, :_anchor_hulls (lines 165-167; :_budgets/_origins/_origins_read stay); L20 pairs park_recipes.gd -> landmark_beam, landmark_proxy, material_slots, recipe_props (653-656); no L16 entry for park_recipes.gd
- git show TIP:scripts/sketch-lint.mjs (BASELINE_RULES, lintL16, lintL20, lintL14) -> L20 message 'never list the pair'; L14 keys are file:var, so moved static vars need baseline key edits
- git show TIP:scripts/sketch-fast.mjs selectTests + HUB_TESTS -> HUB_TESTS = 25; second-hop tests through a src file with >25 direct test namers are skipped
- git log over park_recipes.gd counting changed lines that match anchor names -> 27 commits ever touched anchor lines; last feature change a8ad52fd9 (2026-11-27, 23 lines); since then only sweep commits (3410073e0, a8ce1e2f1)
- git grep tools/test_batch_driver.gd -> const ParkRecipes preload at line 80, ParkRecipes._reset() at line 263; tests/test_batch_reset_test.gd names neither ParkRecipes nor the anchor cache (needs no change)
- git grep tests/unit/model_loads_case.gd -> park_recipes.gd pinned at 4 model reads, all in Placer (none in the anchor block)

**Parts.**
- **Recommendation (coordinator, records only).** Do not brief W12 this round. In pool.tsv add to WORLD-11's recheck at 1e927c66f: the block calls _node, collider_body, tag_cover, in_clear and _v2, and uses GREYBOX/GLB_DIR/GREYBOX_TINT/COL_SUFFIX and RecipeProps; park_recipes calls into it from place, place_row, stands_in, row_paths and Placer. A separate file needs a new L16 loop, a new L20 world->presentation pair, or callables. Only one anchor feature commit since 31 Oct. Then mark it leave, or blocked on the two prerequisites below.
- **Prerequisite 1 (a possible later unit, not W12).** Move the fade meta key and the slot-material lookup that park_recipes takes from RecipeProps (META_FADE, is_slot_role, slot_material) to a script below world, so the old L20 pair park_recipes.gd -> recipe_props.gd goes and no anchor code needs presentation.
- **Prerequisite 2 (decision).** Decide where the keep-clear zones live (clear_zones, spans_park, _zone, in_clear, ROUTE_LANE_HALF_M). park_props, perch_points, matchup_lab and park_ground share them with anchor_posts, so they cannot simply follow the anchors.
- **If W12 is run anyway after both prerequisites.** New src/world/park/park_anchors.gd (plus .uid) holds every ANCHOR_* constant, NATURAL_STANDS, the fit and hull statics and locks, _anchor_lod_cache and _reset, and every block function except a thin place_anchor_field in park_recipes. That wrapper builds the node (_node), the body (collider_body) and the cover tag (tag_cover), then calls one ParkAnchors function. park_recipes preloads ParkAnchors; ParkAnchors preloads nothing from park_recipes. Then move: bowl_approach, perch_points, camp_hub (band_hull), traversal_line, seat_probe, the 17 tests, the driver (ParkAnchors._reset() replaces ParkRecipes._reset()), the 3 L14 baseline keys, and the registry loader text if place_anchor_field's home changes. Prove nothing moved: a scratch probe under artifacts/local builds all six parks non-threaded, base and head, and hashes post positions, every collider_shapes entry (shape class, size/points, global_transform), anchor_draws transforms and _anchor_lod_mesh arrays. The hashes must match. Use anchor_draws, not MultiMesh reads, which are empty headless.

**Left, with reasons.**
- The whole move of the anchor block out of park_recipes.gd this round: every clean split runs into L16 (2-file loop), L20 (new park_anchors.gd -> recipe_props.gd pair, which the lint says never to list) or the no-knob rule (callables for _node, collider_body, tag_cover, in_clear and the mesh/material read)
- A partial move of only the code with no outside needs (variant/turn/quarters, fit table, draws, post cells, band_hull, _tri_spans, _farthest_points, constants; about 200 lines): it leaves anchor_posts, place_anchor_field, anchor_hulls and the view/mesh code in park_recipes, so the anchor field would sit in two files, and it would turn the private _room/_stand_* helpers into a public interface
- Moving the 4 shared helpers down: _node, collider_body and tag_cover are the row-node basics behind every placement in park_recipes (place, place_greybox, place_layer, place_parts, ...), and in_clear belongs with the shared keep-clear zones
- Stale prose pointers that name park_recipes.gd for anchor facts (tools/blender/park/anchor_gap.py docstring with line numbers :1263/:1271 that are already stale, anchors.py, anchor_fit.py, design-v3/park/dressing/park_dam.md, stages/1-park_dam.md): no change while the code stays put

**Done looks like.** Done for this scoping step: verdict "leave", with the seam measured. The coordinator records the recheck on WORLD-11 (tip 1e927c66f) and briefs no writer for W12 in round 68. Nothing in the tree changes. If W12 is reopened after the two prerequisites, done means: park_anchors.gd exists; park_recipes.gd keeps only the place_anchor_field wrapper (5 to 8 lines); no new L16, L20 or L14 baseline entry beyond the 3 renamed L14 keys; every caller is moved in the same commit; the focused anchor tests pass unchanged; and the base/head geometry hash probe over the six parks matches.

**Focused tests.**
- sketches/core-loop/tests/park_anchors_test.gd
- sketches/core-loop/tests/park_field_posts_test.gd
- sketches/core-loop/tests/park_anchor_stand_test.gd
- sketches/core-loop/tests/park_anchor_span_test.gd
- sketches/core-loop/tests/park_anchor_corner_probe_test.gd
- sketches/core-loop/tests/park_park_crown_test.gd
- sketches/core-loop/tests/park_park_dam_test.gd
- sketches/core-loop/tests/park_place_test.gd
- sketches/core-loop/tests/world_lod_and_boss_regression_test.gd
- sketches/core-loop/tests/invisible_walls_test.gd
- sketches/core-loop/tests/flume_post_walls_test.gd
- sketches/core-loop/tests/traversal_measure_test.gd
- sketches/core-loop/tests/slice3_highdraft_mind_perf_test.gd
- sketches/core-loop/tests/bowl_approach_test.gd
- sketches/core-loop/tests/destructibles_world1_test.gd
- sketches/core-loop/tests/park_regions_test.gd
- sketches/core-loop/tests/stocktake_yard_test.gd
- sketches/core-loop/tests/test_batch_reset_test.gd (only to confirm the driver reset still passes; no edit needed)

**Risks.**
- Silent test weakening if anyone moves the block later. tests/park_place_test.gd:29-30 reads ANCHOR_RUNOUT_M/ANCHOR_SIDE_M through get_script_constant_map().get(..., 0.0), and lines 169/212/303/321/372 fall back to []/null/false through _has_static(...). If these names left ParkRecipes, the test would keep passing with zero margins and no planted field. tests/park_anchor_corner_probe_test.gd:47 sets _head from (ParkRecipes as GDScript).source_code.contains("static func anchor_fit_boxes("), so a move would quietly switch the probe to 'base (8 m boxes)' mode. Both must be repointed explicitly.
- tests/slice3_highdraft_mind_perf_test.gd:346 reads ParkRecipes._anchor_lod_cache directly, and tools/test_batch_driver.gd:263 calls ParkRecipes._reset(). Moving the LOD cache means editing both; otherwise L14 reports _anchor_lod_cache as not reset.
- File overlaps if W12 ran: scripts/sketch-lint.baseline.json (owned by held C34; also likely touched by C35); tools/test_batch_driver.gd (C35, static caches cleared between test files). No overlap with C32, C33, T53 or T54: w50_systems_opt_regression_test.gd (T53) only matches through Consumables.ANCHOR_FLARE, and mesh_census_test.gd/resource_digest.gd (T54) do not name park_recipes.
- Narrower sketch:fast picks after a split would skip the whole-park build tests for an anchor-only edit (the hop through park_recipes.gd is a hub with 52 > 25 namers), so the selection gain is partly lost coverage.

**Not settled.**
- I did not run sketch:fast --dry-run to get exact before/after picks. The 52 to about 17 figure is counted by git grep against the selectTests rules (direct namers, HUB_TESTS = 25).
- Whether the coordinator wants Prerequisite 1 (move the slot-material and fade lookups that park_recipes takes from RecipeProps below world) as a separate structure lead. It also clears an L20 baseline pair, but needs its own scoping: RecipeProps.slot_material wraps presentation/material_slots.gd.
- Where the keep-clear zones belong (clear_zones/in_clear/spans_park) is a design call: they started as anchor-post keep-outs but park_props and perch_points now reuse them.
- Whether registry.d/park_anchors.json's loader text would have to change depends on where place_anchor_field ends up. registry-refs only checks the file path when no ':function' follows, so it would stay green either way.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- scripts/placeholder-gate.mjs:113-123 keeps its own JS copy of ANCHOR_KITS and ANCHOR_VARIANTS, and scripts/placeholder-gate.test.mjs:110-127 pins the variant names. This is a mirror, not a load of park_recipes.gd (git grep 'park_recipes' over both files finds 0 lines), so a later move would not break it. A move that renamed or split the kit list would still have to keep the two copies in step.
- Prose that names park_recipes.gd for anchor facts and is not listed in the scope: project-guide/handoff/LESSONS.md:124 (lesson 65, the Placer's anchor_hulls), project-guide/handoff/shared/alpha-status/ambition-map.md:28 (park_recipes.gd place_anchor_field), docs/decisions.tsv (1 hit), and tools/blender/park/anchor_fit.py:5 together with anchors.py:38. ART-MISTAKES.md:113/121 and structure-sweep/world.md (7 hits) are listed in scripts/ci/dated-records.json, so nobody may edit them. None of these breaks a test while the code stays where it is.

**Claims in the scope that are wrong.**
- The scope says only sweep commits (3410073e0, a8ce1e2f1) have touched the file since 28 November. That list is incomplete: the newest commit on park_recipes.gd at the tip is 3a461dc6a ('G23 part 1: tag the true engine and platform quirks', 2 lines). It only retags two quirk comments outside the anchor code, so the finding that there has been no anchor feature work since a8ad52fd9 still stands.
- WORLD-11's own row text still says '1,989 lines ... 625-line seam' in its first sentence. Only the recheck says 1,956. The scope's count (1,956 lines at the tip, checked with wc) is right, and the pool row's first figures are stale.

**Overlap with the unit in flight.**
- W12 changes no files under this verdict, so it overlaps nothing.
- A full move done later would touch files other units own. scripts/sketch-lint.baseline.json (3 L14 keys at lines 165-167) is held by C34 and is likely also touched by C35. tools/test_batch_driver.gd:263 (ParkRecipes._reset()) belongs to C35. T55 may change tests/test_batch_reset_test.gd, which names neither ParkRecipes nor park_recipes (0 lines), so W12 would not need that file. There is no overlap with C32, C33, T53 or T54.

**The plan the check recommends.** The scope's verdict holds: leave W12 and record the recheck. I confirmed the seam at 1e927c66f by reading the code. place_anchor_field (1311) calls _node, collider_body and tag_cover. anchor_posts (1066) calls in_clear and _v2. _post_view (1411) reads RecipeProps.META_FADE. _anchor_read (1677) reads RecipeProps.is_slot_role and slot_material. anchor_hulls (1540) needs _anchor_mesh. place_row, stands_in and row_paths call back into the anchor block.

Neither park_recipes.gd nor any other world/park file except park_map, park_placement and park_schema is in the L16 baseline. A new park_anchors.gd <-> park_recipes.gd loop would therefore need new L16 keys. A park_anchors.gd -> recipe_props.gd load would need a new L20 pair, and the lint message at sketch-lint.mjs:1735 says 'never list the pair'.

No plan leaves less code than 'leave'. The only extra step worth taking is the scope's own Prerequisite 1, as a separately scoped lead: move META_FADE and the slot lookup below world, which also clears baseline line 656. Do that before anyone reopens WORLD-11.

**What the brief must carry.**
- If the coordinator records the recheck, the record goes in pool.tsv's WORLD-11 row (pool.tsv is not in dated-records.json). Do not edit project-guide/handoff/shared/structure-sweep/world.md or ART-MISTAKES.md: both are listed in scripts/ci/dated-records.json (lines 17 and 30).
- Correct the stale first sentence of the WORLD-11 row (1,989 lines / 625-line seam / 15 calls) in the same edit, or say that the recheck replaces it.
- For any later reopen, add scripts/placeholder-gate.mjs and its test to the 'keep in step' list (they mirror ANCHOR_KITS and ANCHOR_VARIANTS), and update LESSONS.md:124 and ambition-map.md:28 if place_anchor_field or anchor_hulls changes home.
- For any later reopen, the two silent soft lookups are mandatory repoints, not optional. tests/park_place_test.gd:29-30 uses get_script_constant_map().get('ANCHOR_RUNOUT_M', 0.0) and line 212 calls _recipes.call('place_anchor_field') guarded by _has_static. tests/park_anchor_corner_probe_test.gd:47 tests source_code.contains('static func anchor_fit_boxes('). If these are not repointed, both tests pass after a move while weakened.
