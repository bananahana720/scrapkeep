# Scope of unit T48, round 65

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T48: the park tests park_a to park_g (sketches/core-loop/tests/park_[a-g]*_test.gd, 42 files) keep only the comments the comment rule allows (LEAD-170, next slice)

**Why.** At tip dbd9b0ace the 42 files `sketches/core-loop/tests/park_[a-g]*_test.gd` hold 929 comment lines. The judge (`readComments` in scripts/lib/comment-lines.mjs) classes 920 of them as other and 9 as machine (all `# smoke:` headers). It finds no quirk tag. `node scripts/strip-comments.mjs --dry-run` with the 42 files as separate arguments prints 42 `total` lines. They add up to 920 deletions in 42 of 42 files, with 0 refused and exit 0. The figure "about 920 deletions in 42 files" in the task holds exactly.

I ran the whole plan on a git scratch copy of the tip under scratchpad/t48:
- Four quirk tags first, then the codemod.
- Token-diff prints identical against the base. A second dry-run deletes 0.
- The judge then reads quirk 4 and machine 9.
- sketch-lint passes with the same totals on base and head (L15=124, L16=112, L19=49, L24=4). `--write-baseline` leaves no diff.
- `--comment-readers` prints 4 of 1619 rows before and after (lore_unlock, screens_first_last, sitting_played_run, w46_hud_findings). None is in this slice, and all 42 slice tests read same.

The slice adds no code and is about the size of T42's (901 lines in 53 files). One writer can finish it in one session.

LEAD-170 row (read whole, status open): it strips test comments one slice at a time so that the final lint rule needs no list. Nothing in the row names a park test. The DEVICES.md "Pins" sinf/cosf note concerns run_tier_test and the posture band tests, which are outside this slice.

**Files it would change.**
- sketches/core-loop/tests/park_anchor_corner_probe_test.gd
- sketches/core-loop/tests/park_anchor_span_test.gd
- sketches/core-loop/tests/park_anchor_stand_test.gd
- sketches/core-loop/tests/park_anchors_test.gd
- sketches/core-loop/tests/park_apron_rim_test.gd
- sketches/core-loop/tests/park_bake_fresh_test.gd
- sketches/core-loop/tests/park_bake_spike_test.gd
- sketches/core-loop/tests/park_breath_test.gd
- sketches/core-loop/tests/park_cable_ends_test.gd
- sketches/core-loop/tests/park_cache_faces_test.gd
- sketches/core-loop/tests/park_cave_in_test.gd
- sketches/core-loop/tests/park_collider_parity_test.gd
- sketches/core-loop/tests/park_cover_tags_test.gd
- sketches/core-loop/tests/park_crib_foot_test.gd
- sketches/core-loop/tests/park_cue_forms_test.gd
- sketches/core-loop/tests/park_cue_late_test.gd
- sketches/core-loop/tests/park_dam_fin_foot_probe_test.gd
- sketches/core-loop/tests/park_dam_rim_roll_test.gd
- sketches/core-loop/tests/park_day_light_test.gd
- sketches/core-loop/tests/park_density_test.gd
- sketches/core-loop/tests/park_dressing_pin_test.gd
- sketches/core-loop/tests/park_event_forms_test.gd
- sketches/core-loop/tests/park_events_ancient_test.gd
- sketches/core-loop/tests/park_events_fleet_test.gd
- sketches/core-loop/tests/park_events_game_test.gd
- sketches/core-loop/tests/park_events_industrial_test.gd
- sketches/core-loop/tests/park_events_test.gd
- sketches/core-loop/tests/park_feature_census_test.gd
- sketches/core-loop/tests/park_field_posts_test.gd
- sketches/core-loop/tests/park_fight_bowl_test.gd
- sketches/core-loop/tests/park_fin_chute_hide_test.gd
- sketches/core-loop/tests/park_flume_lip_notch_probe_test.gd
- sketches/core-loop/tests/park_flume_piers_test.gd
- sketches/core-loop/tests/park_flume_rim_roll_test.gd
- sketches/core-loop/tests/park_footings_test.gd
- sketches/core-loop/tests/park_gap_table_climb_test.gd
- sketches/core-loop/tests/park_graph_precision_test.gd
- sketches/core-loop/tests/park_graph_test.gd
- sketches/core-loop/tests/park_grapple_footing_test.gd
- sketches/core-loop/tests/park_ground_bite_test.gd
- sketches/core-loop/tests/park_ground_surface_test.gd
- sketches/core-loop/tests/park_ground_texture_test.gd

**Searches it ran.**
- Pool row: `git show ${T}:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -P '^LEAD-170\t'` printed 1 row (status open). Model pages read in full: r64-t42.md and scope-r64-t42.md at 4b4b7f945, and STRUCTURE-SWEEP.md "Rules for every writer" at the tip.
- Slice size: `git ls-tree --name-only ${T} -- sketches/core-loop/tests/ | grep -P '^sketches/core-loop/tests/park_[a-g][^/]*_test\.gd$' | wc -l` printed 42. `ls sketches/core-loop/tests/park_[a-g]*_test.gd | wc -l` on the scratch printed 42.
- Codemod: `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/park_[a-g]*_test.gd` on a `git archive` scratch of the tip printed 42 `total` lines summing to 920 in 42 of 42 files, with 0 refused and exit 0.
- Judge classes, from a scratch script that imports readComments: {machine: 9, other: 920}, 0 quirk, 0 refused. Place: 0 inline and 5 trailing (park_density_test.gd:28; park_flume_piers_test.gd:200, 204 and 213; park_ground_surface_test.gd:146). The other comments are whole-line.
- Headers: `git grep -n -P '#\s*(smoke|lint|fast-lane|quirk)' ${T} -- 'sketches/core-loop/tests/park_[a-g]*_test.gd'` printed 9 lines, all `# smoke:` at line 1 or 2. It found no `# lint:`, `# fast-lane sources:` or `# quirk:` line and no marker below line 5.
- Dividers: `git grep -n -P '^\s*# ---' ${T} -- 'sketches/core-loop/tests/park_[a-g]*_test.gd'` printed 3 lines, all in park_anchor_corner_probe_test.gd (lines 101, 142 and 525). None is a `# --- P-C` or `# --- end` marker. The judge calls them other, and the codemod deletes them.
- Quirk candidates: `node scripts/strip-comments.mjs --candidates` over the 42 files printed 17 lines in 10 files. A wider keyword pass (jolt, float, multimesh, srgb, linear, dummy, leak, cache, thread, shader, headless, engine, godot, terrain3d, mac, linux, 4080, 3060, driver, rid and others) over the 920 other lines added park_cable_ends:14, park_collider_parity:31, park_ground_surface:23 and 291, park_ground_texture:54, park_dressing_pin:10 and 24, and park_events_ancient:185. A third pass for errors, frames, ticks, rounding, hashes and platforms found nothing new.
- Existing tags: `git grep -n -P '# quirk:' ${T} -- sketches/core-loop | wc -l` printed 148. Of those, 18 lines name headless MultiMesh or dummy-renderer readback. The one test-side precedent is dress_arb_test.gd:179 (`Godot's headless dummy renderer keeps no MultiMesh transforms, ...`). No tag names get_image.
- The Terrain3D camera comment: `git log --all -S'Terrain3D follows the active camera'` lists 332dda5b0 (r slice), d0b137245 (non-park p slice) and 3fad95e7d (t slice). Each deleted the comment without adding a tag.
- The float32 precedent: T35's commit 4bd44e3d4 tagged `Godot stores transforms in float32` in enemy_mag_trapper_windup_test.gd:11 and enemy_plated_brute_windup_test.gd:60. Its strip commit 18ed93424 deleted 2 other float32 lines untagged.
- Godot probe for the get_image quirk, run with HOME set to a scratch folder and Godot 4.7.2 `--headless`: `ImageTexture.create_from_image(im)`, then two `get_image()` calls, printed `same_instance=true`. Converting the first image to RGB8 changed the format the texture then hands back from 5 (RGBA8) to 4 (RGB8). The headless quirk is real.
- BATCH_SOLO words (scripts/lib/godot-test-runner.mjs:150) in the 920 other lines: 0 hits.
- Comment readers: `node scripts/sketch-fast.mjs --comment-readers` on the tip scratch printed 4 of 1619 differing and exited 1 (lore_unlock_test, screens_first_last_test, sitting_played_run_test, w46_hud_findings_test). All 42 slice tests read `same`. On the simulated head it printed the same 4 of 1619 and exited 1.
- Line cites: `git grep -n -o -P '(?<![a-z0-9_])park_[a-g][a-z0-9_]*_test\.gd(:|#L| line | lines )[\d,\-–]+' ${T} -- .` printed 2 cites, both on HEFT-DESTRUCTIBLES.md (:81 cites park_cover_tags_test.gd:75-77, :205 cites :34). That page is frozen in scripts/ci/dated-records.json. Line 34 is already a header comment unrelated to the claim it backs, and 75-77 point at code, not at a cited comment.
- Prose cites: `git grep -n -i -P '(?<![a-z0-9_])park_[a-g][a-z0-9_]*_test(\.gd)?\b.{0,100}\b(comment|note|header|docstring|marker|top of)\b|...reverse'` printed 0 lines. A pass for dated, header, re-pin and record near a test name over the 35 Markdown or TSV files that name a slice test found only test names, run results and code names such as `OWED := {}`. None of them cites a comment.
- Handbook pages: `git grep -P 'park_[a-g][a-z0-9_]*_test'` over KNOWN-FAILING.tsv, tests/QUARANTINE.tsv, DEVICES.md, CONTRIBUTING.md, GATE.md, ORCHESTRATOR.md, AGENTS.md and LESSONS.md printed 0 lines.
- Code readers: `git grep -n -P 'tests/park_[a-g][a-z0-9_]*_test\.gd' ${T} -- sketches/core-loop scripts tools .github` printed these. Six preloads: director_breather_test and w50_pockets_w2w3_test load park_breath_test; park_park_crown_test loads park_density_test; w50_map_w1_roboquest_test loads park_breath_test, park_feature_census_test and park_cable_ends_test; w50_map_w3_roboquest_test loads park_cable_ends_test. Also sketch-fast.mjs ALWAYS/PATH_RULES path lists (9), sketch-fast.test.mjs (2), selection-mutation.test.mjs:304, timings.json (42 rows) and sketch-lint.baseline.json (2 path keys). None of them reads comment text.
- scripts/gate/map-standard-receipt.mjs TESTS reads test logs (the printed plant lines), not source. `park_cover_tags_test: 3` counts printed plants, not the `# Planted (3 faults)` comment.
- tests/unit/code_citations_case.gd (D19's file) looks up symbols with `(?m)^[^#\n]*\bname\b`, which skips comments. Its CITING park pages name slice tests only by file name. So stripping cannot break it, and the slice does not touch D19's file.

**Parts.**
- **Commit 1: four one-sentence quirk tags (no code token changes).** Make each edit with the file edit tool and find each line by its text. Line numbers are at dbd9b0ace. Each tag is one whole line that starts `# quirk: `, ends in '.' and keeps the original indent.

(1) park_anchors_test.gd:82 is one line with one tab: `# The headless renderer keeps no MultiMesh instance data, so the transforms come from the one function that fills them.` It sits above `var draws := ParkRecipes.anchor_draws(...)` and becomes `	# quirk: Godot's headless dummy renderer keeps no MultiMesh transforms, so the transforms come from ParkRecipes.anchor_draws, the function that fills them.`

(2) park_anchor_corner_probe_test.gd:255-257 are three lines at column 0, directly above `func _drawn_posts`. They start with `# Every drawn post: {"xf" rigid world transform,` and the second contains `(a headless MultiMesh keeps no transforms`. They become `# quirk: Godot's headless dummy renderer keeps no MultiMesh transforms, so the drawn posts come from ParkRecipes.anchor_draws, the call place_anchor_field fills its MultiMesh with.`

(3) park_ground_bite_test.gd:127-128 are two lines with one tab inside `_pin_strata_mean`: `# A copy: headless, get_image() hands back the texture's own image, and the decompress and` / `# convert below would change the format Terrain3D later reads from it.` They become `	# quirk: Godot's headless dummy renderer hands back a texture's own image from get_image(), so the decompress and convert run on a copy.`

(4) park_ground_surface_test.gd:91-92 are the same two lines inside `_pin_floor_mean`, with the same replacement.

A headless Godot 4.7.2 probe confirms the get_image quirk: repeated calls return one shared Image, and converting it changes what the texture hands back. The MultiMesh quirk matches 18 existing tags, among them dress_arb_test.gd:179.

Expected `git diff --shortstat`: 4 files, 4 insertions, 8 deletions. Tag nothing else.
- **Commit 2: run the codemod over the slice.** From the repository root run `node scripts/strip-comments.mjs sketches/core-loop/tests/park_[a-g]*_test.gd`. The glob matches exactly the 42 files; confirm that with `ls` first. Expect 912 deletions in 42 files with 0 refused: 920 less the 8 lines the tags replaced.

Expect `git diff --shortstat HEAD~1` to show 42 files, 5 insertions, 944 deletions, and the branch against its base 42 files, 9 insertions, 952 deletions. The 5 insertions are code lines that lose a trailing comment: park_density_test.gd:28, park_flume_piers_test.gd:200, 204 and 213, and park_ground_surface_test.gd:146. The deletions beyond 912 are blank lines the codemod folds.

Afterwards:
- A second dry-run deletes 0.
- `npm run check:token-diff -- --base <base>` prints identical.
- The judge over the 42 files reads quirk 4 and machine 9, with no other comment left.
- Leave the nine `# smoke:` headers byte for byte: line 1 of park_dressing_pin_test, and line 2 of park_anchor_corner_probe, park_cover_tags, park_crib_foot, park_dam_fin_foot_probe, park_dam_rim_roll, park_flume_lip_notch_probe, park_flume_rim_roll and park_gap_table_climb (including the parenthesised timing notes).
- The 3 `# ---` section dividers in park_anchor_corner_probe_test (101, 142, 525) are other, not P-C, so the codemod deletes them and no hand deletion is needed.
- Edit no Markdown.

**Left, with reasons.**
- park_cable_ends_test.gd:14, `# Vector3 is float32: an end set at exactly the minimum can read a hair under it.`, is stripped, not tagged. Vector3's float32 storage is a documented engine rule, and EPS_M is the project's own tolerance, so this round's definition says it is not a quirk. If the Gate prefers consistency with T35's float32 tags, add a fifth tag in commit 1: `# quirk: Godot stores Vector3 in float32, so an end set at exactly the minimum can read back a hair under it.` That variant is simulated too: commit 1 gives 5 files, 5 insertions, 9 deletions; the codemod deletes 911; the branch gives 42 files, 10 insertions, 952 deletions; the judge reads quirk 5 and machine 9; token-diff is identical. Add park_cable_ends_test to the extra call.
- park_collider_parity_test.gd:31 (`Terrain3D follows the active camera...`) is stripped. Three earlier slices (332dda5b0, d0b137245, 3fad95e7d) stripped the same comment untagged.
- These evidence limits are stripped, as T42 did with terrain_lazy_world: the `Headless Terrain3D draws nothing` sentences (park_ground_bite:13-14, park_ground_surface:14-15, park_ground_texture:5), park_anchors:22 and park_gap_table_climb:23.
- These Terrain3D comments are stripped: the addon's documented formats and behaviour that no code works around (park_ground_surface:23 and 291, park_ground_texture:54, park_apron_rim:7).
- These are stripped as history or project rules: the re-pin history in park_dressing_pin:4-40 (the Mac and Linux rounding lives in tests/support/pin_hash.gd), park_events_ancient:185 (the project's own cleanup), park_anchor_corner_probe:27 and 403, and park_gap_table_climb:12.
- HEFT-DESTRUCTIBLES.md:81, 205 and 275 cite park_cover_tags_test lines 75-77 and 34. The page is frozen in scripts/ci/dated-records.json, and the cites already point at drifted lines. Leave it.
- Every other Markdown page that names a slice test names it by file name or by code name only: map-audit.md, PARK.md, the park stages, dressing and traversal pages, docs/promises/W1-141.md, BACKLOG.md, DECISIONS.md, research/comps and the formal-skill references. Leave them all.
- scripts/sketch-fast.timings.json and scripts/sketch-lint.baseline.json are keyed by path and stay unchanged. The writer still runs `--write-baseline` and confirms there is no diff.
- pool.tsv and units.tsv rows for LEAD-170 are the Gate's to update after the merge.

**Done looks like.** - The 42 park_[a-g] test files hold no comment except the nine `# smoke:` headers (unchanged) and the four one-line `# quirk:` tags (park_anchors_test, park_anchor_corner_probe_test, park_ground_bite_test, park_ground_surface_test).
- The codemod deleted 912 lines in 42 files with 0 refused, and its dry-run over the glob now deletes 0.
- The judge reads quirk 4 and machine 9.
- `npm run check:token-diff -- --base <base>` prints identical.
- `--comment-readers` still shows every slice test as same and exits 1 with its existing rows (4 at dbd9b0ace).
- sketch-lint passes with L15=124, L16=112, L19=49 and L24=4 unchanged, and `--write-baseline` leaves no diff.
- The plain sketch:fast picks 16 tests (0 solo) and lists 42 changed tests as running as on the base:
  - the 8 always tests (every_script_compiles, unit_suite, test_tool_owners, asset_registry, identity_value_lint, colour_meanings, new_world_cost, app_shell);
  - the 3 canaries (enemy_catch_trap_asset, codex_coverage, presentation_random_lint);
  - 5 readers: w50_map_w1_roboquest, w50_map_w3_roboquest and w50_pockets_w2w3 (no timings rows, so 180 s estimates), park_park_crown and director_breather.
- No Markdown page changes, and no comment is added apart from the four tags.
- CI is green, and the draft PR against entropy/gate gives the deletion count, the four tags, and the token-diff result.

**Focused tests.**
- node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/park_[a-g]*_test.gd (base: 920 in 42 of 42 files, 0 refused; head: 0 for every file)
- npm run check:token-diff -- --base origin/entropy/gate (identical)
- node scripts/sketch-fast.mjs --comment-readers (all 42 slice tests same; exit 1 from rows outside the slice)
- node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate (plain; picks 16 as listed in done; about 42 s at width 15 by the timings, but the three w50 readers have no timings row)
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate --base-check --test park_anchors_test --test park_anchor_corner_probe_test --test park_ground_bite_test --test park_ground_surface_test --test park_density_test --test park_flume_piers_test. This covers the four tagged files and every trailing-comment strip, all of which the plain call skips as running as on the base. Timings: 0.4, 22.7, 17.5, 5.7, 29.2 and 3.4 s. None has a KNOWN-FAILING row. Add --test park_cable_ends_test if the fifth tag is taken.
- npm run sketch:lint (pass; then node scripts/sketch-lint.mjs --sketch core-loop --write-baseline leaves no diff)

**Risks.**
- Quirk calls are judgement. The get_image call is backed by a headless Godot 4.7.2 probe: repeated `get_image()` calls return the same Image, and `convert` on it changes what the texture hands back. The MultiMesh call rests on 18 existing tags and the project memory note. The float32 line is the one borderline case: the Gate should pick strip (the primary plan, 912 deletions, quirk 4) or tag (911, quirk 5) before writing the brief.
- Each tag must end in '.'. Otherwise the judge's continuation rule keeps the next whole-line comment at the same column as quirk. Two tags sit inside function bodies with one tab. After commit 2, check that the judge reads exactly 4 quirk and 9 machine lines.
- The plain call runs w50_map_w1_roboquest, w50_map_w3_roboquest and w50_pockets_w2w3 as readers. They have no timings row, so the 180 s estimate each is a default and the real wall time is unknown. None of them is on KNOWN-FAILING.
- The glob depends on today's file names. If another unit adds a park_[a-g] test, the count changes. Confirm with `ls` that it matches 42 files before running.
- HEFT-DESTRUCTIBLES.md (frozen) line cites drift further after the strip. Frozen pages are never edited, so this is expected.

**Not settled.**
- Strip or tag park_cable_ends_test.gd:14 (the float32 note). The plan strips it under this round's rule that documented engine rules and project tolerances are not quirks, but T35 (4bd44e3d4) tagged a matching float32 note. Both variants are simulated with exact figures, as listed under leave.
- The plain sketch:fast pick is from `node scripts/sketch-fast.mjs --base HEAD~2 --dry-run` on a scratch git repo. I did not run any of the picked Godot tests. The token-diff identity is the proof that no code token changed.
- Overlap: no file overlap with any round-65 candidate. T44 to T47 take s and w tests, T49 takes park_r to park_z, G61 the tree bot tests and the nightly list, and G62 the kinetic sheet tool. There is also no overlap with an in-flight unit: T40 takes l and m tests, D18 the motion, customize and registry files, and D19 ROSTER-LOOK, PILOT-CLIPS and code_citations_case.gd. code_citations_case skips comment text and names slice tests only by file name, so landing order is free. If T40 lands first, the `--comment-readers` row count in the receipt may differ; the slice's own rows stay same.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- None of substance. One small gap: the scout's Godot probe for the get_image quirk used `ImageTexture.create_from_image`. The textures the two tests actually read come from `PaletteMaterials.look_texture` (sketches/core-loop/src/presentation/palette_materials.gd:60), which returns an imported `res://assets/textures/<id>.webp`, so a CompressedTexture2D. Both texture types reach `RenderingServer.texture_2d_get` on the dummy renderer, so the tag wording 'Godot's headless dummy renderer hands back a texture's own image from get_image()' still holds. The probe just did not use the real path.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** No better plan. The scout's two commits leave the least code: four one-line quirk tags, then the codemod. I re-ran the plan from scratch on a git copy of dbd9b0ace and every figure matched:\n- The glob matches 42 files.\n- The dry-run prints 42 `total` lines that sum to 920.\n- The tag commit's shortstat is 4 files, 4 insertions, 8 deletions.\n- The codemod deletes 912. Its commit is 42 files, 5 insertions, 944 deletions; against the base the branch is 42 files, 9 insertions, 952 deletions.\n- `node scripts/token-diff.mjs --base HEAD~2` prints identical.\n- A second dry-run deletes 0.\n- After the strip, the only whole-line comments left are the nine `# smoke:` headers and one `# quirk:` line in each of park_anchors, park_anchor_corner_probe, park_ground_bite and park_ground_surface.\n- `sketch-fast --dry-run` picks 16 tests (0 solo), with the same list and the same 42 files reported as running as on the base.\n\nLanding order is free:\n- No file overlaps T44 to T47 (the s and w tests), T49 (park_r to park_z), G61 or G62.\n- No file overlaps T40, D18 or D19. code_citations_case.gd, which D19 owns, skips comment text, so the strip cannot break it.\n- park_park_crown_test, which preloads park_density_test, is a p test and belongs to no candidate.\n\nI could not re-run sketch-lint. My scratch copy left out src/, and the lint crashed on a missing class_def.gd. The scout's figures (L15=124, L16=112, L19=49, L24=4, and `--write-baseline` leaving no diff) stand on its own run.

**What the brief must carry.**
- Find each tag target by its text, not by line number. I checked all four at the tip:
- park_anchors_test.gd:82 has one tab and starts `# The headless renderer keeps no MultiMesh instance data`.
- park_anchor_corner_probe_test.gd:255-257 are at column 0, directly above `func _drawn_posts`.
- park_ground_bite_test.gd:127-128 have one tab, inside `_pin_strata_mean`.
- park_ground_surface_test.gd:91-92 have one tab, inside `_pin_floor_mean`.
Every tag ends in '.' so the judge's continuation rule does not pull in the next comment.
- The names in the tags exist at the tip: ParkRecipes.place_anchor_field (park_recipes.gd:1311) calls anchor_draws (park_recipes.gd:1351, defined at 1657). The tested texture comes from PaletteMaterials.look_texture, an imported .webp, not an ImageTexture. The tag wording holds for both, so the brief should not claim the probe ran on the exact texture type.
- The plain sketch:fast call runs w50_map_w1_roboquest, w50_map_w3_roboquest and w50_pockets_w2w3 as readers. None of them has a row in scripts/sketch-fast.timings.json (grep count 0), so each is planned at the default 180 s, and with the slot wait and the import stage the plain call could pass the 600 s foreground cap. Under AGENTS.md, the writer runs it in the foreground to completion with the longest tool timeout and wraps each check in `timeout 2400`. If the call is killed at the cap, rerun it; do not call it red.
- The plain call lists all 42 changed tests, the 4 tagged ones included, as 'run as on the base (same code and smoke header)' and does not run them. The extra call with --base-check (park_anchors, park_anchor_corner_probe, park_ground_bite, park_ground_surface, park_density, park_flume_piers) is therefore required, not optional. Start it alongside the plain call.
- Decide the park_cable_ends_test.gd:14 float32 question (strip, quirk 4, 912 deletions; or tag, quirk 5, 911 deletions) before the brief goes out, and write the chosen figures into 'done'.
- The `--comment-readers` total depends on landing order. At dbd9b0ace it is 4 differing of 1619, but it may differ once T40 lands. The receipt checks only that every slice test reads `same`.
- Edit no Markdown. HEFT-DESTRUCTIBLES.md (listed in scripts/ci/dated-records.json) cites park_cover_tags_test.gd:75 and :34, and those cites already point at drifted lines. PARK.md:529 is cited from a trailing comment on park_density_test.gd:28 that the codemod strips. That only removes a citation from the test; PARK.md itself stays untouched.
