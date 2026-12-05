# Scope of unit T47, round 65

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T47: the top-level tests whose names start with we or wo keep only the comments the comment rule allows (LEAD-170, next slice)

**Why.** LEAD-170 (open, read in full) strips test comments one slice at a time so its final lint rule needs no exception list. At dbd9b0ace the globs `sketches/core-loop/tests/we*_test.gd sketches/core-loop/tests/wo*_test.gd` match 50 files. The codemod's dry run over them deletes 1181 lines in 46 of the 50 files, with nothing refused and exit 0. That is not the brief's "about 1078 in 42": I summed the per-file `total` lines over a `git archive` of dbd9b0ace and got 1181 in 46. The judge (`readComments`) reads 1181 other and 2 machine lines, and no quirk tag exists yet. The machine lines are `world1_run_test.gd:1` `# smoke: bots timeout=1800s ...` and `world_grade_test.gd:2` `# fast-lane sources: res://src/presentation/display.gd`. No we or wo test appears in `--comment-readers` (4 of 1619 rows differ at the tip: lore_unlock, screens_first_last, sitting_played_run and w46_hud_findings, none in this slice). No script, Godot scanner, KNOWN-FAILING row or live page reads a comment of these tests. I simulated the whole plan on a scratch git copy of dbd9b0ace:
- token-diff printed identical, and a second dry run deleted 0.
- The judge then reads quirk 3 and machine 2.
- sketch-lint is unchanged (L15=124 L16=112 L19=49), and `--write-baseline` produced no diff.
- The plain sketch:fast dry run picks 12 tests (about 7 s) and lists 46 changed tests as running as on the base.
The slice is mechanical, similar in size to T42 (896) and T39 (1288), and fits one writer in one session.

**Files it would change.**
- sketches/core-loop/tests/weak_points_test.gd
- sketches/core-loop/tests/weapon_cadence_test.gd
- sketches/core-loop/tests/weapon_driver_test.gd
- sketches/core-loop/tests/weapon_envelope_test.gd
- sketches/core-loop/tests/wear_trail_flashes_test.gd
- sketches/core-loop/tests/word_room_test.gd
- sketches/core-loop/tests/work_machines_test.gd
- sketches/core-loop/tests/works_surge_test.gd
- sketches/core-loop/tests/world1_day_rows_test.gd
- sketches/core-loop/tests/world1_loot_fixes_test.gd
- sketches/core-loop/tests/world1_run_test.gd
- sketches/core-loop/tests/world_ambush_test.gd
- sketches/core-loop/tests/world_bet_test.gd
- sketches/core-loop/tests/world_boss_files_test.gd
- sketches/core-loop/tests/world_cache_test.gd
- sketches/core-loop/tests/world_codex_test.gd
- sketches/core-loop/tests/world_devices_by_map_test.gd
- sketches/core-loop/tests/world_director_test.gd
- sketches/core-loop/tests/world_event_progress_test.gd
- sketches/core-loop/tests/world_events_test.gd
- sketches/core-loop/tests/world_flow_test.gd
- sketches/core-loop/tests/world_fx_dressing_test.gd
- sketches/core-loop/tests/world_fx_grain_test.gd
- sketches/core-loop/tests/world_fx_sound_test.gd
- sketches/core-loop/tests/world_fx_test.gd
- sketches/core-loop/tests/world_grade_test.gd
- sketches/core-loop/tests/world_interact_test.gd
- sketches/core-loop/tests/world_launch_test.gd
- sketches/core-loop/tests/world_look_acts_test.gd
- sketches/core-loop/tests/world_one_G_test.gd
- sketches/core-loop/tests/world_one_ktree_test.gd
- sketches/core-loop/tests/world_one_mass_k_test.gd
- sketches/core-loop/tests/world_one_mass_r_test.gd
- sketches/core-loop/tests/world_one_mass_s_test.gd
- sketches/core-loop/tests/world_one_rtree_test.gd
- sketches/core-loop/tests/world_one_shell_card_test.gd
- sketches/core-loop/tests/world_one_shell_kest_test.gd
- sketches/core-loop/tests/world_one_shell_rivet_test.gd
- sketches/core-loop/tests/world_one_shell_sable_test.gd
- sketches/core-loop/tests/world_one_stree_test.gd
- sketches/core-loop/tests/world_one_wardens_test.gd
- sketches/core-loop/tests/world_route_test.gd
- sketches/core-loop/tests/world_sites_test.gd
- sketches/core-loop/tests/world_stages_test.gd
- sketches/core-loop/tests/world_table_test.gd
- sketches/core-loop/tests/world_warden_flow_test.gd

**Searches it ran.**
- Slice: `git ls-tree --name-only $T -- sketches/core-loop/tests/ | grep -P '^sketches/core-loop/tests/w[eo].*_test\.gd$'` lists 50 files, 100 entries with their .uid files. None is owned by T40, D18 or D19, and none matches another candidate's names (T46 takes wa, wh and wi).
- Codemod at the tip (`git archive` scratch): `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/we*_test.gd sketches/core-loop/tests/wo*_test.gd` prints 50 total lines summing to 1181 in 46 of 50 files, with no refused line and exit 0. Four files have nothing to delete: weapon_ball_craft_test, wear_fraction_debt_test, world23_flourishes_test and world_lod_and_boss_regression_test. The largest counts are weapon_cadence 202, world_one_shell_kest 74, world_one_shell_rivet 64, world_one_shell_sable 61 and world1_run 57.
- Judge, a scratch script importing `readComments` from scripts/lib/comment-lines.mjs over the 50 files: other 1181, machine 2 (world1_run_test.gd:1 `# smoke: bots ...` and world_grade_test.gd:2 `# fast-lane sources: res://src/presentation/display.gd`), quirk 0.
- Marker lines: `git grep -n -P '#\s*(smoke|lint|fast-lane|quirk)\b|#\s*---' $T -- 'sketches/core-loop/tests/we*_test.gd' 'sketches/core-loop/tests/wo*_test.gd'` printed 11 lines:
- the 2 headers above;
- `world1_loot_fixes_test.gd:26 # smoke: timeout=180s`, at line 26, which the runner never reads (MARKER_LINES is 5). The judge calls it other, so the codemod deletes it. Its 180 s equals the runner's default TIMEOUT_MS of 180_000, so nothing changes;
- 8 plain `# --- name ---` dividers (world_one_rtree:280, shell_kest:126 and 246, shell_rivet:132, 206, 366, 390 and 510, stree:251). None is a `# --- P-C` or `# --- end` row, so the judge calls them other and the codemod deletes them.
- Comment readers: `node scripts/sketch-fast.mjs --comment-readers` on the tip scratch printed `4 of 1619` (lore_unlock, screens_first_last, sitting_played_run, w46_hud_findings) and exited 1. All 50 we and wo rows read `same` for names, batch and guard, so no BATCH_SOLO word sits in a slice comment. After the simulated strip it still prints the same 4 and exits 1.
- Quirk candidates: `node scripts/strip-comments.mjs --candidates` over the slice gave 23 lines in 14 files. A wider `git grep -n -i -P '#.*\b(jolt|solver|float32|quantiz\w*|compress\w*|import\w*|multimesh|srgb|linear|leak\w*|thread\w*|shader|freed|segfault\w*|crash\w*|driver|gpu|vulkan|metal|mac|linux|...)\b'` gave 18 lines. An engine-word grep (godot|engine|precision|rounding|render|glb|gltf|blender|...) gave 24 lines. The new hits were world_grade_test.gd:91 `# Environment stores floats at single precision.` and world_fx_sound_test.gd:16 `16-bit rounding`.
- Existing tags: `git grep -n -P '# quirk:' $T -- sketches/core-loop` filtered by compress, light, crash, srgb and precision found these:
- world_look.gd:541 `# quirk: Light3D freed with a stage crashes Godot 4.7.2 Forward+ on the next boss entry.` (the cache's crash, reused word for word);
- indicator.gd:48 (the sRGB vertex colour tag in src, so the test's sRGB notes are stripped);
- enemy_swatter_asset_test:236 and dress_mhi_assets_test:163 (vertex compression);
- enemy_mag_trapper_windup_test:11 and enemy_plated_brute_windup_test:60 `Godot stores transforms in float32, so a pose read back is this close to the value written.` (the precedent for the Environment single-precision tag).
`src/world/cracked_cache.gd` carries no tag for the crash.
- Code readers: `git grep -n -P '(res://)?tests/w[eo][a-z0-9_]*_test(\.gd)?' $T -- sketches/core-loop ':!*.md'` printed 4 lines:
- kest_clacker_test.gd:6 preloads world_one_shell_kest_test;
- tools/work_machines_scan.gd:1 extends work_machines_test;
- test_tool_owners_test.gd:21 allow-lists `world23_flourishes_test.gd:_skip_and_nonblocking` (that file has nothing to delete);
- the work_machine_rows.json `note` names the test.
None reads comment text. Source reads inside the slice (FileAccess and SourceScan, 15 sites) read only src, docs or JSON, never a test.
- Scanners of res://tests: code_citations_case `_missing` searches `(?m)^[^#\n]*\bname\b`, so it already ignores comments and stripping cannot break a cite. test_tool_owners names only world23 from the slice. sketch-lint before and after: L1=15 L11=53 L14=127 L15=124 L16=112 L19=49 L20=247, unchanged. The baseline's L15 entries (weapon_cadence, weapon_driver, works_surge, world_one_mass_s, world_one_stree) and L16 entries (weapon_ball_craft, world_one_rtree) keep their counts, and `--write-baseline` gave no diff.
- Line cites: `git grep -n -o -P '(?<![a-z0-9_])(we|wo)[a-z0-9_]*_test\.gd(:|#L| lines? )[\d,\-–]+' $T -- .` printed 7 lines:
- MOTION-SPEC.md:97 and 209, `world_one_shell_sable_test.gd:267` and `:267-270` (D18's file; at the tip these lines are already code that has nothing to do with RopeExit);
- COSMETICS-ART-BRIEFS.md:63, `world_one_shell_sable_test.gd:16`, a header comment that this strip deletes (D18 freezes this page);
- LOOP-REDESIGN.md:16, `tests/world_route_test.gd:6-12`, the header comment this strip deletes (a design page pinned to `Base: proto/core-loop-v2 at 19fc173`);
- PILOT-CLIPS.md:47, `world_one_shell_rivet_test.gd:194`, `_sable_test.gd:269` and `_kest_test.gd:267` (D19's file; the section from 1.2 on goes to D20; these lines have already drifted onto other code);
- world.md:264, `works_surge_test.gd:375` (frozen in dated-records.json).
- Prose cites: `git grep -n -i -P '(we|wo)..._test(\.gd)?\b.{0,80}\b(comment|note|header|docstring|marker|says|explains)\b' and the reverse order` found:
- pool.tsv:433, LEAD-214, landed through T19;
- DESIGN-NOTES.md:1387 and 1404, a log about the world_one_ktree_test header comment;
- WORLD-FX.md:16, whose 'header' means tools/world_fx_capture.gd.
None is a live reader.
- Other mentions are all test names, none a comment: scripts (gate.test 13, pc.mjs SCOPED_ALWAYS, shard.mjs, six-pilots-receipt.mjs, which reads world1_run_test's log and not its source, sitting-producers.test, sketch-lint.mjs:863, world1-bands.rows.json), the live pages (GATE.md:11, ORCHESTRATOR.md:26, CONTRACTS.md:789 and 879, ROSTER-LOOK.md:459, 471 and 483, the park stage pages, docs/promises, BACKLOG, PILOT-CADENCE, PILOTS.md:24, weaponcadence-coverage.md:112) and the JSON files. KNOWN-FAILING.tsv has 0 we or wo rows and QUARANTINE.tsv has 0. DEVICES.md and CONTRIBUTING.md name no slice test.
- Other candidates: `git ls-tree -r --name-only $T -- sketches/core-loop | grep -i kinetic` names G62's files (tools/kinetic_sheet_capture.gd, tests/kinetic_sheet_capture_test.gd). G61 owns tree_bot_test, tree_bot_later_seeds_test and sketch-nightly. T44 to T46, T48 and T49 use globs that do not meet we* or wo*. There is no file overlap.
- Simulation on a scratch git repo from the tip:
- Commit 1 (three tags): `git diff --shortstat` printed 3 files, 3 insertions, 7 deletions. The dry run then gave 1174 in 46 of 50.
- Commit 2 (codemod): 1174 deleted in 46 files, 0 refused, shortstat 46 files, 90 insertions, 1221 deletions.
- Branch against the base: 46 files, 93 insertions, 1228 deletions.
- `node scripts/token-diff.mjs --base HEAD~3` printed `token-diff: identical`, and a second dry run deleted 0.
- The judge then reads quirk 3 and machine 2.
- `node scripts/sketch-fast.mjs --base HEAD~3 --dry-run` printed 46 changed paths and selected 12 tests (0 solo, about 7 s at width 13), with 46 changed tests listed as running as on the base.
- Trailing strips (the 90 insertions): weapon_cadence_test 85, weapon_envelope_test 3 (`GATE_ENVELOPE := false # PC-PACK flips this to true.`, `live_charges`, `hits`), world_one_mass_r_test 1 (`parts_heft`) and world_one_shell_sable_test 1 (`SHELL_TRIS := 6500`). None is on an `extends` line (`grep -P '^\+\s*extends'` printed 0).

**Parts.**
- **Commit 1: three one-sentence quirk tags (no code token changes).** Make each edit with the file edit tool and find each line by its text. The line numbers below are at dbd9b0ace. Each tag is one whole line that starts `# quirk: `, ends in '.' and keeps the original indent.

(1) world_cache_test.gd lines 141-142, two tabs, inside `if _cache != null:` directly above the check 'cache adds no dynamic light': `# A per-cache light freed on a stage change segfaulted Godot 4.7.2 Forward+ at the` / `# next boss entry (GPU only); the rim is an emissive lip instead.` becomes `# quirk: Light3D freed with a stage crashes Godot 4.7.2 Forward+ on the next boss entry.` (the wording of world_look.gd:541). cracked_cache.gd has no tag, and the check beside it guards the workaround.

(2) world_grade_test.gd line 91, two tabs, directly above the 'WG-5 BASE %s matches the run's preset' check with its `< 0.0001` tolerance: `# Environment stores floats at single precision.` becomes `# quirk: Godot's Environment stores floats at single precision, so a value read back is within 0.0001 of the one written.` (the precedent is the float32 tags in enemy_mag_trapper_windup_test:11 and enemy_plated_brute_windup_test:60).

(3) world_one_shell_sable_test.gd lines 332-335, column 0, directly above `const WELD := 0.0002`: the four lines from `# Open (one triangle) and non-manifold ...` to `# apart: vertices within WELD of an earlier one take its key.` become `# quirk: Godot's import compresses each surface's positions on its own, so a seam between two surfaces lands a few hundredths of a millimetre apart.`

Expect `--shortstat` to show 3 files, 3 insertions, 7 deletions. Tag nothing else. These are stripped, not tagged:
- world_fx_sound_test.gd:117: the bus falling back to Master is documented engine behaviour, and the check label says what the test needs.
- world_fx_sound_test.gd:15-16: the 16-bit slack is the project's own tolerance.
- world_look_acts_test.gd:265-266: FADE_SELF is documented visibility-range behaviour, and `level_alpha` models it.
- world_look_acts_test.gd:14-15 and 345-346: the sRGB note on the PC renderer is tagged in src at indicator.gd:48, and this test only checks the flag.
- world_one_mass_r_test.gd:52-53: the hit stop is the project's own wall-time behaviour.
- world_one_shell_sable_test.gd:71: Godot's node-name rule turning Blender dots into underscores is documented.
- The 'Godot axes' notes at kest:99, rivet:77 and sable:58.
- The headless evidence limits: word_room:15, works_surge:23, world1_day_rows:7, world1_run:13 and 33, world_codex:5, world_director:5, world_events:9, world_fx_grain:7, world_fx:4 and world_look_acts:28.
- world_interact:33, sable:493, and the history at world_fx:314 and weapon_driver:15 and 256.
- **Commit 2: run the codemod over the slice.** Confirm first that `ls sketches/core-loop/tests/we*_test.gd sketches/core-loop/tests/wo*_test.gd | wc -l` prints 50. Then, from the repository root, run `node scripts/strip-comments.mjs sketches/core-loop/tests/we*_test.gd sketches/core-loop/tests/wo*_test.gd` (two separate glob arguments; no `!`, so an interactive zsh is safe too).

Expect 1174 deletions in 46 files with 0 refused: 1181 less the 2, 1 and 4 lines the tags replaced. Expect `git diff --shortstat HEAD~1` to show 46 files, 90 insertions, 1221 deletions, and the branch against its base 46 files, 93 insertions, 1228 deletions.

The 90 insertions are trailing comments dropped from code lines: weapon_cadence_test 85, weapon_envelope_test 3, world_one_mass_r_test 1 and world_one_shell_sable_test 1. The codemod also deletes:
- the eight plain `# --- name ---` dividers in world_one_rtree, shell_kest, shell_rivet and world_one_stree (the judge calls them other; no reader);
- the dead `# smoke: timeout=180s` at world1_loot_fixes_test.gd:26. The runner reads only lines 1-5, and 180 s is already its default, so nothing changes.

Leave these byte for byte, since the judge keeps both and G52 compares them: world1_run_test.gd:1 `# smoke: bots timeout=1800s (...)` and world_grade_test.gd:2 `# fast-lane sources: res://src/presentation/display.gd`. After the commit, a second dry run must delete 0, and the judge over the 50 files must read exactly quirk 3 and machine 2.

**Left, with reasons.**
- The line cite at LOOP-REDESIGN.md:16 (`tests/world_route_test.gd:6-12`, the header comment this strip deletes). The page is a design record pinned to `Base: proto/core-loop-v2 at 19fc173`, so treat it as dated and edit no Markdown, as T42 did. A later docs unit can freeze it or name the route test's checks.
- The line cite at COSMETICS-ART-BRIEFS.md:63 (`world_one_shell_sable_test.gd:16`, a header comment this strip deletes). D18 adds this page to dated-records.json as a frozen record of commit b96c2fa.
- The line cites at MOTION-SPEC.md:97 and 209 (sable_test.gd:267 and 267-270). The file is D18's, and D18 is replacing its cites with names. At the tip these lines have already drifted onto unrelated code.
- The line cites at PILOT-CLIPS.md:47 (rivet:194, sable:269, kest:267). The file is D19's, and the brief leaves PILOT-CLIPS from section 1.2 on to D20. These lines have already drifted.
- The frozen line cite at world.md:264 (works_surge_test.gd:375), the log entries at DESIGN-NOTES.md:1387 and 1404, and the rows in docs/decisions.tsv: all dated records.
- The two tool-read headers (world1_run_test.gd:1 and world_grade_test.gd:2), byte for byte.
- The w4* and w5* top-level tests (for example w45_*, w46_hud_findings_test, which is a `--comment-readers` row, and w50_*). Neither T46 nor T47 takes them, so a later slice does.
- sketch-fast.test.mjs's `--comment-readers` CLI test. Four rows remain after this slice, so the command still exits 1.
- A possible duplicate outside this unit: world_one_shell_sable_test.gd has its own `open_edges`/`_weld`, while the kest and rivet shell tests call `Revolvers.open_edges` from rivet_revolvers_test.gd. Merging them would change code, not comments, so at most it is a lead. I did not check whether the two behave the same.
- pool.tsv and units.tsv updates for LEAD-170 are the Gate's after the merge.

**Done looks like.** - The 46 changed files hold no comment except world1_run_test.gd:1 `# smoke:`, world_grade_test.gd:2 `# fast-lane sources:` and the three one-line `# quirk:` tags in world_cache_test, world_grade_test and world_one_shell_sable_test.
- The codemod deleted 1174 lines in 46 files with 0 refused, and its dry run over `we*_test.gd wo*_test.gd` now deletes 0.
- The judge reads quirk 3 and machine 2 over the 50 files.
- `npm run check:token-diff -- --base <base>` prints identical.
- `--comment-readers` still lists no we or wo row; the count is 4 at dbd9b0ace, fewer if T40 lands first, and the command still exits 1.
- sketch-lint passes with L15=124, L16=112 and L19=49 unchanged, and `--write-baseline` adds no entry.
- The plain sketch:fast picks 12 tests: the 8 always tests, 3 canaries, and kest_clacker_test as the reader of world_one_shell_kest_test. It lists 46 changed tests as running as on the base.
- No Markdown page changes, and no comment is added beyond the three tags.
- CI is green on a draft PR against entropy/gate titled 'T47: the top-level tests starting with we or wo lose their explanatory comments'. The PR gives the deletion count, the three tags and the token-diff result.

**Focused tests.**
- node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/we*_test.gd sketches/core-loop/tests/wo*_test.gd (base: 1181 in 46 of 50, 0 refused; after commit 1: 1174; head: 0 in every file)
- npm run check:token-diff -- --base origin/entropy/gate (exit 0, identical)
- node scripts/sketch-fast.mjs --comment-readers (no we or wo row; 4 of 1619 at dbd9b0ace; exit 1)
- A scratch judge tally under artifacts/local that imports readComments over the 50 files: quirk 3, machine 2, other 0
- node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs
- npm run sketch:lint (pass; L15=124 L16=112 L19=49 unchanged; `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline` leaves no diff)
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate (plain call, about 7 s of tests. Picks: every_script_compiles (which also compiles tools/work_machines_scan.gd, the tool that extends work_machines_test), unit_suite (code_citations_case and the other res://tests scanners), test_tool_owners, asset_registry, identity_value_lint, colour_meanings, new_world_cost and app_shell; canaries enemy_catch_trap_asset, codex_coverage and presentation_random_lint; kest_clacker_test as a reader)
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate --base-check --test world_cache_test --test world_grade_test --test world_one_shell_sable_test --test weapon_cadence_test --test weapon_envelope_test --test world_one_mass_r_test --test world1_loot_fixes_test (start it together with the plain call; about 36 s serial by timings.json: 8.2, 5.0, 0.5, 9.8, 0.2, 7.0 and 5.4 s). It covers the three tagged files, every trailing-comment strip and the dead smoke marker, all of which the plain call skips as running as on the base.

**Risks.**
- world1_run_test (`# smoke: bots`, 458 s in timings and a 1800 s cap) loses 57 comment lines below its header. Keep it out of every Godot call. The proof that nothing changed is token-diff identity plus the line-1 header left byte for byte. Its header text is what pc.mjs, shard.mjs and the runner read.
- Each tag must end in '.' or the judge keeps the next comment line. After commit 2, check the judge reads exactly quirk 3 and machine 2. The world_cache and world_grade tags sit inside function bodies with two tabs.
- The quirk calls are judgement. These are true as far as I know, but I did not run Godot to confirm them:
- the Light3D crash, already tagged in src at world_look.gd:541;
- Environment properties stored as 32-bit floats;
- per-surface vertex compression on import.
Stripping the bus fallback, FADE_SELF and the sRGB notes follows the brief's rule that documented engine rules and tags already in src are not repeated.
- The two globs depend on today's file names. If another unit adds a we* or wo* test, the count changes. Confirm the 50-file match with `ls` before running the codemod.
- The brief's expected figure ('about 1078 deletions in 42 files') does not match the tip. I measured 1181 in 46 of 50 at dbd9b0ace with the same command, so the brief should carry 1181, then 1174 after the tags.
- D18 and D19 rewrite pages that cite the shell tests (MOTION-SPEC, PILOT-CLIPS), and D18 freezes COSMETICS-ART-BRIEFS. There is no file overlap. Each must cite names, not new line numbers. code_citations_case already ignores names that appear only in comments, so this strip cannot break a cite that holds today. Landing order is free.

**Not settled.**
- I did not run Godot. The identical token stream, the unchanged lint and the 12-test pick rest on Node runs over a scratch git copy of dbd9b0ace. The first Godot proof is the plain call's every_script_compiles and unit_suite, plus the extra --test call.
- Whether the Gate wants world_cache_test.gd:141-142 tagged in the test, as I propose, or stripped because world_look.gd:541 already carries the same crash quirk. If stripped, commit 1 becomes 2 files, the codemod count 1176, and the judge quirk 2.
- Whether world_grade_test.gd:91 (Environment single precision) counts as a quirk or as a documented engine rule. I followed the float32 windup-test precedent and tagged it. If it is stripped, the count becomes 1175 and the judge quirk 2.
- Whether world_fx_sound_test.gd:117 (a missing bus reads back as Master) should be a tag. I strip it as documented AudioStreamPlayer fallback behaviour.
- Overlap with other round-65 candidates: none at the file level. T44 and T45 take s tests, T46 takes wa, wh and wi, T48 and T49 take park tests, G61 takes tree_bot and sketch-nightly, and G62 takes kinetic_sheet_capture. The in-flight units are T40 (l and m tests), D18 (MOTION-SPEC, CUSTOMIZE, the shell layer JSON, registry.json, dated-records.json) and D19 (ROSTER-LOOK, PILOT-CLIPS, code_citations_case). Any landing order works. The `--comment-readers` row count in the receipt depends on whether T40 (lore_unlock) lands first.
- I checked prose cites only by line-number forms and by the words comment, note, header, docstring, marker, says and explains near a test name. A page that paraphrases one of these comments without those cues could have slipped through.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Minor slip: the scope calls the existing Light3D crash tag 'world_look.gd:541'. Its full path is sketches/core-loop/src/presentation/world_look.gd:541. `git show <tip>:sketches/core-loop/src/world/world_look.gd` fails because no file sits at that path. The tag text matches the scope word for word.
- Minor and depends on the machine: the scope says the plain sketch:fast pick takes 'about 7 s at width 13'. My dry run of the simulated branch (`node scripts/sketch-fast.mjs --base HEAD~2 --dry-run`) printed 'selected 12 tests (0 solo), about 5s at width 16'. every_script_compiles alone is listed at 48.4 s and unit_suite at 17.4 s. The 12 tests it picks are the same as the scope's, and kest_clacker_test is picked as the reader of world_one_shell_kest_test. The brief should give only the pick, with no time figure.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** No plan leaves meaningfully less code, so the two commits stay as they are. If the Gate wants fewer lines, it can strip world_cache_test.gd:141-142 instead of tagging it. src/presentation/world_look.gd:541 already carries the same Light3D quirk, and the check label 'cache adds no dynamic light' says what the test guards. Commit 1 then touches 2 files, the codemod deletes 1176, and the judge reads quirk 2 and machine 2. Both choices obey the rules, so the Gate decides. Landing order against T40, D18, D19 and the other round-65 candidates is free. No file overlaps: T46 takes the wa, wh and wi tests, T44 and T45 the s tests, T48 and T49 the park tests, G61 tree_bot and sketch-nightly, and G62 kinetic_sheet_capture. D18 and D19 own only Markdown, JSON and code_citations_case.

**What the brief must carry.**
- Use the right figures: at dbd9b0ace the codemod dry run deletes 1181 lines in 46 of 50 files, not the candidate text's 'about 1078 in 42'. After commit 1 it deletes 1174. I checked this on a git archive scratch copy by summing the per-file total lines: 1181 46, then 1174 46 after the three tags.
- Cite the existing tag by its full path, src/presentation/world_look.gd:541, so the tag in world_cache_test can be compared with it word for word.
- Leave weapon_envelope_test.gd:25-26 and the trailing '# PC-PACK flips this to true.' on line 33 to the codemod. PILOTS.md:24 names the constant `GATE_ENVELOPE` and does not quote the comment. weapon_envelope_test reads PILOTS.md, not the reverse, and `git grep GATE_ENVELOPE|PC-PACK` finds no script that rewrites that line.
- Expected results after both commits, all reproduced on a scratch copy:
- `git diff --shortstat` against the base: 46 files, 93 insertions, 1228 deletions.
- token-diff prints 'identical'.
- The judge reads quirk 3 at world_cache_test:132, world_grade_test:73 and world_one_shell_sable_test:288 (line numbers after the strip), and machine 2 at world1_run_test:1 and world_grade_test:2.
- A second dry run deletes 0.
- `--comment-readers` still prints '4 of 1619' with no we or wo row.
- sketch-lint passes with the baseline unchanged (L15=124, L16=112, L19=49, L20=247).
- Have the writer make the quirk edits by matching each line's text, not its line number. I checked the world_cache lines on a tab-marked dump (<T> for each tab): lines 141 and 142 are each indented with two tabs, inside `if _cache != null:`.
- Give the plain sketch:fast call by what it picks, not by a time estimate: the 8 always tests, 3 canaries and kest_clacker_test. Keep world1_run_test (`# smoke: bots`, cap 1800 s) out of the extra --test call.
