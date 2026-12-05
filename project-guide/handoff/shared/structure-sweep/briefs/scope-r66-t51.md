# Scope of unit T51, round 66

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T51: the park_h to park_p tests, tests/trees, table_invariants_test, test_batch_reset_test and src/boss/boss.gd keep only the comments the comment rule allows (the next slice of LEAD-170, built the same way as T44). Everything was counted at 4e08355ba on a scratch git copy of the whole tip.

**Why.** At tip 4e08355ba, `node scripts/strip-comments.mjs --dry-run` over the slice (34 files passed as separate arguments) exits 0 with 0 refused. Its per-file `total` lines add up (field 5) to 699 deletions in 31 of 34 files. 26 of the 27 park_[h-p] tests change; park_natural_cue_test has nothing to delete. In tests/trees, child_runs.gd loses 26 and tree_bot_run.gd 10; presentation_random_child.gd and tree_play_run.gd have nothing to delete. table_invariants_test loses 30, test_batch_reset_test 12 and boss.gd 4.

boss.gd is the last src file with comments. Its 4 lines (758-761, above `_step_trail`) sit inside the text that `BASE_LOGIC_SHA` in tests/boss_pickup_asset_test.gd hashes: the slice runs from `func _spawn_pickup` up to the next "\nfunc ". So the slice must re-pin that constant in the same commit. DEEP-SWEEP.md line 43 allows this, and G23 did the same.

I ran the whole slice on a scratch git copy of the tip:
- **Lint:** sketch-lint counts are unchanged (L1=15, L15=124, L16=112, L19=49, L20=247 on base and head), and `--write-baseline` leaves no diff.
- **Comment readers:** `--comment-readers` reads every slice test as `same` before and after. Its only DIFFERS row is w46_hud_findings_test, which belongs to T50.
- **Node tests:** the four focused files pass, 163 tests.
- **Whole tree:** at the tip, the dry-run over all 2402 tracked `.gd` files under sketches/core-loop (outside addons/) deletes 3869 lines in 162 files. Every one of those files falls in four slices: T47 (46 files, 1181 lines), T49 (52 files, 905), T50 (33 files, 1084) and T51 (31 files, 699). G61's files hold no deletable line. Once T47, T49, T50 and T51 land, the dry-run over every tracked `.gd` file deletes 0, so the next unit can turn on the lint rule for `.gd`.
- **Other kinds:** outside `.gd`, the codemod still finds 225 lines in 27 `.gdshader`/`.gdshaderinc` files (26 under assets/, plus tools/blender/dig_stone/target_bed4.gdshaderinc) and 61 lines in 11 `.mjs` files outside scripts/. These are .agents/skills/scrapkeep-verify-web drivers, project-guide/handoff/sitting-kit, tests/*.mjs and the check-skills fixtures. A lint rule over every kind the codemod reads would trip on them, so the lint unit must cover `.gd` only or take these first.

The slice fits one writer in one session: three mechanical commits and one plain sketch:fast call. That call is heavy, because tests/trees/child_runs.gd is a hub file and comment-only changes to non-test files are not skipped. Its dry-run picks 97 tests (19 solo), about 893 s at width 15, and sends 13 tests to the staging full gate and 33 to the bot shards. That is still within the 17 to 35 minutes writers saw on 4 December.

**Files it would change.**
- sketches/core-loop/tests/park_holes_test.gd
- sketches/core-loop/tests/park_hollow_lift_roll_test.gd
- sketches/core-loop/tests/park_horizon_boxes_test.gd
- sketches/core-loop/tests/park_landmark_sight_test.gd
- sketches/core-loop/tests/park_landmarks_test.gd
- sketches/core-loop/tests/park_map_test.gd
- sketches/core-loop/tests/park_mind_quote_once_test.gd
- sketches/core-loop/tests/park_music_cues_test.gd
- sketches/core-loop/tests/park_music_hold_game_test.gd
- sketches/core-loop/tests/park_music_layers_test.gd
- sketches/core-loop/tests/park_music_multi_game_test.gd
- sketches/core-loop/tests/park_music_suspend_game_test.gd
- sketches/core-loop/tests/park_natural_projection_test.gd
- sketches/core-loop/tests/park_natural_test.gd
- sketches/core-loop/tests/park_over_greybox_test.gd
- sketches/core-loop/tests/park_park_crown_test.gd
- sketches/core-loop/tests/park_park_dam_test.gd
- sketches/core-loop/tests/park_park_flume_test.gd
- sketches/core-loop/tests/park_park_islands_test.gd
- sketches/core-loop/tests/park_park_pit_test.gd
- sketches/core-loop/tests/park_park_sinkhole_test.gd
- sketches/core-loop/tests/park_permanent_capacity_test.gd
- sketches/core-loop/tests/park_place_test.gd
- sketches/core-loop/tests/park_pockets_test.gd
- sketches/core-loop/tests/park_prepare_test.gd
- sketches/core-loop/tests/park_props_test.gd
- sketches/core-loop/tests/trees/child_runs.gd
- sketches/core-loop/tests/trees/tree_bot_run.gd
- sketches/core-loop/tests/table_invariants_test.gd
- sketches/core-loop/tests/test_batch_reset_test.gd
- sketches/core-loop/src/boss/boss.gd
- sketches/core-loop/tests/boss_pickup_asset_test.gd
- docs/promises/W1-141.md

**Searches it ran.**
- Slice size: `ls sketches/core-loop/tests/park_[h-p]*_test.gd | wc -l` printed 27. tests/trees holds 4 .gd files (child_runs, presentation_random_child, tree_bot_run, tree_play_run).
- Codemod: `node scripts/strip-comments.mjs --dry-run <the 34 files as separate arguments>` exited 0 with no refused line. It printed 34 `total` lines; field 5 sums to 699 deletions in 31 of 34 files. The three files with 0 are park_natural_cue_test, trees/presentation_random_child.gd and trees/tree_play_run.gd. 4 of the 699 are trailing comments (park_landmark_sight_test.gd lines 43-46, on GRID_M, EYE_M, SAMPLE_M and ROOF_M, which cite PARK.md:529); the codemod keeps the code and drops the comment there.
- Judge: a scratch script that imports readComments from scripts/lib/comment-lines.mjs counts other 699, machine 2 and quirk 0 at the tip. The 2 machine lines are park_hollow_lift_roll_test.gd:2 `# smoke: timeout=900s` and park_permanent_capacity_test.gd:1 `# smoke: solo timeout=360s (259 s alone ...)`.
- Marker lines: `grep -n -P '#\s*(smoke|lint|fast-lane|quirk)\b|# --- '` over the slice printed only those 2 headers. There is no `# fast-lane sources:` header, no `# lint:`, no `# --- ` divider, no `# smoke:` line below line 5 and no existing quirk tag.
- BATCH_SOLO words: running the runner's BATCH_SOLO regex over the comment lines finds only test_batch_reset_test.gd:89 ('warm'). Its batch result is false/false either way, so nothing changes.
- Strings: test_batch_reset_test.gd has 6 code lines with '#' inside a string (258, 360, 522, 525, 527, and 630 with "extends SceneTree # a note"). The judge lists only its 12 whole-line comments (88-89, 118, 146, 219, 422-424, 459-462), and token-diff after the strip is identical for that file. Nothing inside a string is taken for a comment.
- Quirk candidates: `node scripts/strip-comments.mjs --candidates` gave 6 lines: park_music_hold_game_test:61, park_music_suspend_game_test:59, park_props_test:13, 1171 and 1267, and trees/child_runs.gd:11. A wider grep of the comment lines for words like godot, engine, thread, headless, float, clock, wall, kill, pid, waitpid, physics, crash and leak added child_runs.gd 6, 25 and 119; test_batch_reset_test 422-424 and 459-462; park_park_islands 16; park_prepare 88-89 and 151-152; park_music_hold_game 60 and 204; and park_music_multi_game 65.
- Existing tags: `git grep -h -P '#\s*quirk:'` over sketches/core-loop printed 164 lines in 129 files. Relevant ones: tools/test_batch_driver.gd:136-137 (the SceneTree process order and process_tweens quirk), park_props.gd:69 and :1687 (the headless dummy rasterizer is not thread-safe), and audio.gd:154, :187 and :1042. No tag covers waitpid or kill with -1: `git grep -n -P 'waitpid|kill\(-1\)|pid -1'` found only child_runs.gd:25 and :119.
- Comment readers: `node scripts/sketch-fast.mjs --comment-readers` at the tip printed '1 of 1619' (DIFFERS w46_hud_findings_test, batch false/true) and exited 1. Every slice test is `same`, and table_invariants_test reads guard true/true. The trees helpers are not *_test.gd files, so the report does not list them. After the simulated slice it still prints 1 of 1619.
- Hash pins: `git grep -n -P 'BASE_LOGIC_SHA|5484caf73102'` found tests/boss_pickup_asset_test.gd:8 and :162; the other two BASE_LOGIC_SHA tests hash other files. A Node script that copies the test's slicing (find `func _spawn_pickup`, cut out the mesh block, end at the next "\nfunc ", apply the material_override replace) reproduces 5484caf73102cd9c3968cbb0be4a4f493859dadd9e3516406978f95238820e95 at the tip. After the boss.gd strip the same script gives 6ff125fb29f803add07ffd6080cdc6396e56632b8fddce2882604ea640bfbe3e. Of the 36 test and tool files that call a hash function, none other hashes the source of a slice file; bot_park_trace_repeat, seed_isolation and trace_readonly hash child outputs.
- boss.gd text readers: `git grep -n -P 'res://src/boss/boss\.gd'` found brindle_flume_ride_sounds_test:134 (reads `_publish("boss_attack_telegraphed"` lines) and bmb_seams_case:260 (looks for 'reward_gates.gd' and '\tctx.player.shove_now('). Neither reads comment text. The four comment phrases ('one way scrap is gained', 'never mints cogs', 'reclaim chime', 'spill trail') appear elsewhere only as design-page prose or test labels.
- Line cites: `git grep -n -o -P '(?<![a-z0-9_])(park_[h-p][a-z0-9_]*_test\.gd|child_runs\.gd|tree_bot_run\.gd|tree_play_run\.gd|presentation_random_child\.gd|table_invariants_test\.gd|test_batch_reset_test\.gd|boss\.gd)(:|#L| line | lines )[\d,\-–]+'` printed 45 hits. Three cite park tests: docs/promises/W1-141.md:24 `park_park_dam_test.gd:48` (exact today: `const SIGHT_SHARE := 0.85`, which moves to line 21 after the strip), project-guide/handoff/shared/world1/map-audit.md:6 `park_park_dam_test.gd:48,170` (dated, 'Read at 75099fa70') and docs/decisions.tsv:507 `park_map_test.gd:119-120` (a dated ledger). Four cite test_batch_reset_test, all on frozen surveys. The rest cite boss.gd, on frozen surveys, logs, research/comps, world1 audits, GROUNDING.md (frozen) and E1-DENSITY.md (dated 'Base b980ff5'). Every boss.gd cite above line 758 stays put; the ones below it had already drifted.
- Prose cites: `git grep -i -P` for a slice name within 100 characters of comment, docstring, header, 'the note', says or marker, over *.md, *.tsv, *.mjs, *.gd and *.json, found one reader-shaped hit: tests/park_service_lift_roll_test.gd:4-6 says park_hollow_lift_roll_test.gd's 'header has the method, the readings and the guard'. That is a park_s test owned by T49, and T49's dry-run deletes those 3 lines. The other hits name tests or rows only.
- Callers of the trees helpers: `git grep -n -P 'tests/trees/'` found 60 test files that preload child_runs.gd or the tree runs. Others name them without reading comments: DEVICES.md:23 and CONTRACTS.md:672 (both by name), scripts/sketch-nightly.mjs:70 (a path key in the L1 list), sketch-lint.baseline.json:17 (path-keyed) and design-v3/pilots/cannon.md:519 (dated). In sketch-fast's index every caller is a code reference (t1); none reads child_runs.gd's source text.
- PIN_RECORD: `git grep -n PIN_RECORD` shows the recording instruction in park_props_test.gd:14's comment lives in code too: tests/support/pin_hash.gd:34's failure message ('record it with PIN_RECORD=1 SCRAPKEEP_ALLOW_PIN_RECORD=1'). Deleting the comment loses nothing.
- KNOWN-FAILING: park_permanent_capacity_test is a flake row (243 s, about 20 children); the plain call does not run it because its code is unchanged. In the plain pick, park_reactor_boundary_test (flake, T49's file, run only) runs in the fast lane. posture_bands_mind_test (red) is deferred to the staging full gate, and arrival_census, bot_chain_hand, bot_completionist_repeat, posture_bands_flume, posture_bands_reactor and skill_band (red) and bot_park_trace_repeat (flake) go to the bot shards, so the fast call runs none of those. tests/QUARANTINE.tsv holds only its header.
- Pick: on the simulated three commits, `node scripts/sketch-fast.mjs --base <base> --dry-run` gave 97 tests (19 solo), about 893 s at width 15, 13 past the budget and 33 for the bot shards; hub child_runs.gd; 27 changed tests run as on the base. Split by part: the tests alone pick 16 (0 solo, about 37 s; readers w50_map_w1_roboquest, w50_map_w3_roboquest, park_service_lift_roll, site_markers and park_natural_cue). trees alone picks 34 (18 solo, about 884 s, 8 deferred, 31 shards). boss.gd with the re-pin picks 76 (6 solo, about 303 s, 5 shards).
- Whole tree: `node scripts/strip-comments.mjs --dry-run $(git ls-files 'sketches/core-loop/*.gd' | grep -v /addons/)` (2402 files) exited 0 with 0 refused and 3869 deletions in 162 files. By glob that is T47 we/wo 46 files and 1181 lines, T49 park_[r-z] 52 and 905, T50 w[145] 33 and 1084, T51 31 and 699, and nothing else.

**Parts.**
- **Commit 1: two quirk tags in tests/trees/child_runs.gd (no code token changes).** Use the file edit tool and find each line by its text. At the tip, lines 25 and 119 each read `\t\t\t# A child that never started (pid -1) must not reach waitpid(-1) or kill(-1).` (three tabs). Line 25 is in `run`, above `r["timed_out"] = r["pid"] > 0 and OS.is_process_running(r["pid"])`. Line 119 is in `run_launched`, above `r["live"] = r["pid"] > 0`. Replace each with one whole line, keeping the three tabs: `\t\t\t# quirk: Godot's OS.is_process_running and OS.kill pass the pid on to waitpid and kill, where -1 means every process, so a child that never started is never polled or killed.` This is outside behaviour (Godot handing a raw pid to POSIX) that the `pid > 0` guard beside each line works around, and no tag covers it anywhere. Expect 1 file, +2/-2. Do not add a note at the third guard (`"live": pid > 0` in `_start`). Tag nothing else; strip every other candidate, for these reasons:
- test_batch_reset_test 422-424 and 459-462: the SceneTree order quirk is already tagged where it lives, at tools/test_batch_driver.gd:136-137.
- park_props_test 1266-1267: the worker race with the headless renderer is already tagged at park_props.gd:69 and :1687, as T44 ruled for scatter_rows.
- park_props_test 12-14: pin rounding is the project's own tolerance, and pin_hash.gd's failure message says how to record a pin.
- park_music_hold_game 60-61 and 204, park_music_multi_game 65, park_music_suspend_game 59: the project's own audio pump, virtual clock and grid.
- park_park_islands 16: project history.
- park_prepare 88-89 and 151-152, child_runs 6 and 11-15: project facts.
- park_props 1171: design.
- **Commit 2: run the codemod over the slice apart from boss.gd.** From the repository root, first confirm `ls sketches/core-loop/tests/park_[h-p]*_test.gd | wc -l` prints 27. Then run `node scripts/strip-comments.mjs sketches/core-loop/tests/park_[h-p]*_test.gd sketches/core-loop/tests/trees/*.gd sketches/core-loop/tests/table_invariants_test.gd sketches/core-loop/tests/test_batch_reset_test.gd` (33 files as separate arguments). Expect 693 deleted in 30 of 33 files with 0 refused (field 4 of the `total` lines); `git diff --shortstat HEAD~1` should show 30 files, 4 insertions, 713 deletions. The 4 insertions are park_landmark_sight_test.gd's four const lines losing their trailing PARK.md:529 comments. `npm run check:token-diff -- --base <base>` prints identical at this commit. Leave the 2 `# smoke:` headers byte for byte. In the same commit, replace `tests/park_park_dam_test.gd:48` in docs/promises/W1-141.md (row c2) with `` `SIGHT_SHARE` in `tests/park_park_dam_test.gd` ``. That page is a live promise card, and this commit moves the cited line from 48 to 21 (+1/-1). If the Gate wants no Markdown in a comment slice, leave it and record it instead (see leave).
- **Commit 3: strip boss.gd and re-pin BASE_LOGIC_SHA in the same commit.** Run `node scripts/strip-comments.mjs sketches/core-loop/src/boss/boss.gd`: it deletes 4 in 1 file, lines 758-761 above `func _step_trail`. In tests/boss_pickup_asset_test.gd, use the file edit tool to change `const BASE_LOGIC_SHA := "5484caf73102cd9c3968cbb0be4a4f493859dadd9e3516406978f95238820e95"` to `"6ff125fb29f803add07ffd6080cdc6396e56632b8fddce2882604ea640bfbe3e"`. Expect `--shortstat` to show 2 files, +1/-5. The hash covers the text from `func _spawn_pickup` up to the next "\nfunc ", outside the mesh block, so these four comment lines are inside it. DEEP-SWEEP.md (line 43) and STRUCTURE-SWEEP.md hard limit 6 require the new value in the same commit, and G23 re-pinned the same way. A Node copy of the test's slicing reproduces the old value at the tip and gives the new one; boss_pickup_asset_test runs in the plain call (t0, changed) and confirms it in Godot. Two alternatives were weighed and rejected: changing the test to end its slice at the last code line (that edits a protected guard) and leaving boss.gd to the lint unit (that only moves the same re-pin later). Against the base, the branch is 32 files, +7/-720 (+1 file and +1/-1 with W1-141.md). `npm run check:token-diff -- --base <base>` then prints exactly one line, `sketches/core-loop/tests/boss_pickup_asset_test.gd:8:8 STRING("\"5484caf7…\"") -> STRING("\"6ff125fb…\"")`, and exits 1. That single re-pin line is the proof that nothing else changed.

**Left, with reasons.**
- Leave the two `# smoke:` headers byte for byte: park_hollow_lift_roll_test.gd:2 `# smoke: timeout=900s` and park_permanent_capacity_test.gd:1 `# smoke: solo timeout=360s (259 s alone uncapped …)`. The runner reads them; an edit changes how those tests run.
- Leave the third pid guard in child_runs.gd `_start` (`"live": pid > 0`) without a tag. The unit adds no comment, only converts the two existing notes.
- Leave map-audit.md:6 (`park_park_dam_test.gd:48,170`, dated 'Read at 75099fa70') and docs/decisions.tsv:507 (`park_map_test.gd:119-120`, a dated ledger row) unchanged. Dated records keep their cites.
- Leave every boss.gd line cite unchanged. The ones on frozen surveys, GROUNDING.md, DESIGN-NOTES.md, research/comps, the world1 critiques and E1-DENSITY.md (dated 'Base b980ff5') are records, and every cite above line 758 does not move.
- If the Gate rules out a Markdown edit in a comment slice, leave docs/promises/W1-141.md:24 and record the stale cite in LEAD-170 or in a D unit. It becomes stale (48 should read 21) when this slice lands.
- Leave tests/park_service_lift_roll_test.gd:4-6, which names park_hollow_lift_roll_test's header. It is T49's file, and T49's codemod deletes those 3 lines.
- Leave sketch-fast.test.mjs's `--comment-readers` CLI test and the w46_hud_findings_test row to T50. This slice changes no reader row.
- Leave scripts/sketch-fast.timings.json, scripts/sketch-lint.baseline.json and the L1 entry for child_runs.gd. They are path-keyed, and `--write-baseline` leaves no diff.
- Leave the 225 comment lines in 27 `.gdshader`/`.gdshaderinc` files and the 61 `.mjs` lines in 11 files outside scripts/. They are outside this `.gd` slice; the lint unit must decide which kinds its rule covers.

**Done looks like.** The codemod deleted 693 lines in 30 files in commit 2 and 4 in boss.gd in commit 3, with 0 refused. Its dry-run over the 34 slice files now deletes 0. Over those 34 files the judge counts machine 2 (the two `# smoke:` headers) and quirk 2 (child_runs.gd's two tags), and nothing else. `git grep -h -P '^\s*#'` over the slice prints 4 lines (it printed 697 at the base).

Token-diff against the base prints exactly the BASE_LOGIC_SHA string change in boss_pickup_asset_test.gd:8 and nothing else; it printed identical after commit 2. boss_pickup_asset_test passes with the new hash 6ff125fb29f803add07ffd6080cdc6396e56632b8fddce2882604ea640bfbe3e. `--comment-readers` still prints 1 of 1619 (w46_hud_findings_test) and exits 1.

sketch-lint passes with L1=15, L15=124, L16=112, L19=49 and L20=247 unchanged, and `--write-baseline` leaves no diff. The plain sketch:fast picks about 97 tests (19 solo), with child_runs.gd as a hub and 27 changed tests run as on the base. W1-141.md cites `SIGHT_SHARE` instead of a line number. No comment is added or reworded, and every check passes.

After T47, T49, T50 and this unit land, the codemod's dry-run over every tracked `.gd` file under sketches/core-loop deletes 0.

**Focused tests.**
- node scripts/strip-comments.mjs --dry-run <the 34 slice files> (base: 699 in 31 of 34, 0 refused; head: 0)
- npm run check:token-diff -- --base <base> (after commit 2: identical; at head: exactly the BASE_LOGIC_SHA line)
- node scripts/sketch-fast.mjs --comment-readers (1 of 1619, w46_hud_findings_test only; exit 1)
- node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs (163 pass on the simulated head)
- SMOKE_SLOTS=3 npm run sketch:fast -- --base <base> (plain, no --test; about 97 tests, 19 solo, about 893 s at width 15). It already runs boss_pickup_asset_test (changed, t0); the boss.gd folder guards, including table_invariants_test; the child_runs.gd readers (tree_play_test, signal_wire_test, ending_rid_test, bot_audio_clock_test and the bot_* fast tests); and the park readers (park_service_lift_roll_test, which extends park_hollow_lift_roll_test, w50_map_w1/w3_roboquest, site_markers_test, park_natural_cue_test)
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate --base-check --test test_batch_reset_test --test park_landmark_sight_test --test park_props_test (extra call, about 34 s by timings.json). It covers the file whose strings hold '#', the only file where code lines are rewritten (four trailing comments) and the largest strip (86 lines); the plain call runs none of them because their code is unchanged
- npm run sketch:lint and node scripts/sketch-lint.mjs --sketch core-loop --write-baseline (no diff)
- npm run check:docs and npm run check:project (only if W1-141.md is edited)

**Risks.**
- The plain call is heavy: about 893 s at width 15 plus the slot wait, 19 solo tests, and 13 tests deferred to the staging full gate (tree_bot_test and tree_bot_later_seeds_test, G61's files, among them; they are only run, never edited). The writer must use the nohup and background-wait pattern. park_reactor_boundary_test is a known flake that the fast lane runs; posture_bands_mind_test (red) is deferred and the other red rows are bot shards, so the fast call does not run them.
- Token-diff is not 'identical' at the head. The re-pin must be the only difference, so the brief must say to expect exactly that one STRING line and exit 1, and to check identical after commit 2.
- The re-pin value comes from a Node copy of the test's slicing. That copy reproduces the old value exactly, but only boss_pickup_asset_test in the plain call proves the new value in Godot. If the merge tip changes boss.gd's `_spawn_pickup` region before this lands, recompute the hash.
- Each quirk tag must stay one whole line that starts `# quirk: ` and ends in '.', or the judge reads a following comment as part of the quirk. Check quirk 2 and machine 2 after commit 3.
- The quirk wording claims Godot passes the pid straight to waitpid and kill. The existing note already makes that claim; I did not read Godot 4.7.2's source. If the Gate prefers, strip both notes instead: 2 more deletions, and the judge counts quirk 0.
- The globs depend on today's file names. Confirm 27 park_[h-p] tests and 4 trees files before the run.

**Not settled.**
- Whether the pid -1 notes in child_runs.gd count as a quirk. I propose tagging both, because each is an outside Godot or POSIX behaviour the `pid > 0` guard beside it works around, and the project tags each such workaround site. Tagging only line 25 is defensible too: 1 fewer tag, 1 more deletion.
- Whether a comment slice may edit docs/promises/W1-141.md. Its exact cite `park_park_dam_test.gd:48` goes stale when this slice removes the header above it. I recommend the one-cite fix (name `SIGHT_SHARE`) in commit 2; otherwise record it for a D unit.
- I did not run Godot. The figures come from Node on a scratch git copy of the whole tip: the codemod, the judge, token-diff, sketch-lint, the sketch-fast dry-run, `--comment-readers`, the four Node test files, and the hash copied in Node. The plain call is the first Godot proof.
- Overlap and landing order: T51 shares no file with T50, D20, D21, G63, G64, T52 or C31 (C31 edits src/combat/combat.gd and rogue.gd), nor with the in-flight T47, T49 or G61. Any order works. Landing after T49 is slightly better, because park_service_lift_roll_test's lines naming the hollow lift header then go first. The 'dry-run over every tracked .gd file deletes 0' state needs all four of T47, T49, T50 and T51 landed.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- sketches/core-loop/design-v3/park/stages/1-park_dam.md:697 says "`park_park_dam_test` is re-pinned (dated header 2026-10-16)". That is prose about the header this slice deletes (park_park_dam_test.gd lines 3-27). The scope's prose search required the `.gd` suffix, so it missed this line. The sentence sits in a dated pass record (the 16 Oct Tests paragraph), and 1-park_dam.md is not listed in scripts/ci/dated-records.json. No check reads it: code_citations_case lists 1-park_dam.md in CITING, but it checks only line tokens and backticked symbol shapes, and the regex `^[^#\n]*` in `_missing` skips comment lines. So it breaks nothing. The brief should still name it as a deliberate leave (a record of a past pass) or as an optional edit that drops the parenthetical. It must not go unmentioned.

**Claims in the scope that are wrong.**
- Commit 1 tags line 25 of child_runs.gd as a quirk beside a guard that does something. In `run`, every entry of `running` comes from `_start`, which returns `"live": pid > 0` (child_runs.gd line 197). Line 25 sits inside `for r in running.filter(func(r): return r["live"])`, so `r["pid"] > 0 and` on line 26 is always true there, and that guard is dead. The live pid guard is line 120, `r["live"] = r["pid"] > 0`, in `run_launched`. Without it, a -1 pid from `OS.create_process` would reach `OS.is_process_running` (line 98) and `OS.kill` (line 103). Tag only line 119 and strip line 25. That gives 694 deletions in commit 2, not 693, and the judge counts quirk 1 and machine 2 over the slice. `git grep -h -P '^\s*#'` then prints 3 lines, not 4. Deleting the dead `r["pid"] > 0 and` itself changes code tokens, so it goes to a new lead and not into this comment slice.
- The proposed quirk wording says -1 'means every process' for both calls. Each call reads -1 its own way: waitpid(-1) waits on any child, so Godot's is_process_running would reap and steal a sibling child's exit status, and kill(-1) signals every process the user owns. Suggested one-sentence wording, ending in '.': `# quirk: Godot hands the pid straight to POSIX waitpid and kill, where -1 means any child and every process, so a child that never started is never polled or killed.` Like the scout, I did not read Godot 4.7.2's source; the OS_Unix kill and is_process_running shape is from memory.
- Under 'Prose cites', the scope says one reader-shaped hit exists (park_service_lift_roll_test.gd:4-6). There is a second one, 1-park_dam.md:697 (see missed_callers). It does not affect any test.

**Overlap with the unit in flight.**
- No file-level overlap with T47, T49, G61, T50, D20, D21, G63, G64, T52 or C31. docs/promises/W1-141.md and tests/boss_pickup_asset_test.gd are named by no other candidate.
- T49 (park_r-z): park_service_lift_roll_test.gd extends park_hollow_lift_roll_test.gd, and its lines 4-6 name the parent's header. That file is T49's, and T49's codemod deletes those lines. Any order works; landing after T49 is slightly cleaner.
- G61 owns tests/tree_bot_test.gd and tests/tree_bot_later_seeds_test.gd, which preload tests/trees/tree_bot_run.gd and child_runs.gd. T51 edits those helpers, and G61's files are only run, deferred to the staging full gate. If G61's diff turns out to touch tests/trees/*.gd, T51 must wait for it. The brief should make the writer check `git diff --name-only` of G61's branch before the first write.
- G63 edits scripts/sketch-fast.mjs (path rules). T51 edits no sketch-fast file, but if G63 lands first the 97-test pick may shift. Rerun `--dry-run` on the actual base.
- Later conflict, not this round: open LEAD-393 (pool.tsv) adds a case to tests/test_batch_reset_test.gd. Whichever unit takes it after T51 must start from the stripped file.

**The plan the check recommends.** Keep the scope's three commits with one change. In commit 1, tag only child_runs.gd line 119, the comment above `r["live"] = r["pid"] > 0` in `run_launched`, using the tighter wording above. Strip line 25: it sits above a guard that can never be false, because `_start` already sets live = pid > 0. Commit 2 then deletes 694 lines in 30 files and 0 are refused. Re-pin BASE_LOGIC_SHA in the same commit as the boss.gd strip; I reproduced 5484caf7… at the tip and 6ff125fb29f803add07ffd6080cdc6396e56632b8fddce2882604ea640bfbe3e after the strip, using a Node copy of the test's slicing. The docs/promises/W1-141.md cite fix (`SIGHT_SHARE` in `tests/park_park_dam_test.gd`) is worth keeping. W1-141.md is not in dated-records.json, and T31 and T35 set the precedent of fixing a live cite in a comment slice. Record a new lead for the unreachable `r["pid"] > 0 and` in `run`. It is a code change on a hub file, so it does not belong in this slice.

**What the brief must carry.**
- Tag only child_runs.gd line 119 (the text `# A child that never started (pid -1) must not reach waitpid(-1) or kill(-1).` above `r["live"] = r["pid"] > 0`). Strip the identical line 25 in `run`: its guard is unreachable because `_start` returns `"live": pid > 0`. Find the lines by their context, since the two texts are identical. Use one whole line that starts `# quirk: ` and ends in '.'.
- Adjust the expected counts for one tag. Commit 2 deletes 694 in 30 of 33 files with 0 refused. Over the 34 files the judge counts quirk 1 and machine 2, and `git grep -h -P '^\s*#'` over the slice prints 3 lines.
- Name sketches/core-loop/design-v3/park/stages/1-park_dam.md:697 ('re-pinned (dated header 2026-10-16)') as a known leave: it is a record of the 16 Oct pass, it names a header the slice deletes, and no check reads it.
- Record a new lead for the unreachable `r["pid"] > 0 and` at child_runs.gd line 26 in `run`; it is out of scope for a comment slice.
- Before the first write, confirm that G61's branch does not touch tests/trees/*.gd. If it does, wait for G61 to land.
- Recompute the boss.gd hash on the actual base, from `func _spawn_pickup` to the next "\nfunc " with the mesh block cut out. If `_spawn_pickup` or `_step_trail`'s header changed since 4e08355ba, the new value differs from 6ff125fb…. The test's `.replace` of the `node.material_override = _pickup_materials[material_key]` line matches nothing at the tip, so it does not affect the value.
- State that docs/promises/W1-141.md is not in scripts/ci/dated-records.json, so editing its one cite is allowed. Run `npm run check:docs` after that edit.
