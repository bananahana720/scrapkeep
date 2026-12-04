# Scope of unit T28, round 57

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T28: strip explanatory comments from the top-level Godot tests whose names start with "a" (the next tests slice of LEAD-170)

**Why.** At tip 80ed26881 the 93 top-level `sketches/core-loop/tests/a*.gd` files hold 1181 lines that start with `#` (in 91 files). The existing codemod `scripts/strip-comments.mjs` refuses no file and would delete 1173 comments from 90 files, keeping the 12 lines a tool reads. A second pass finds nothing left. The deletions are mechanical and the tool proves them: the codemod already refuses any file whose code tokens would change. I checked every reader and none depends on the deleted lines. All 93 tests read the same with and without their comments (`--comment-readers`). No test hashes or line-pins these files' text, and no scanner expects a comment in them. This removes about 1259 lines (1169 comment lines plus about 86 blank lines the codemod collapses) and moves LEAD-170 toward its no-list lint rule. One writer can do it in one session: one codemod run, two one-word quirk tags and the proofs.

**Files it would change.**
- sketches/core-loop/tests/ability_swap_pressure_test.gd
- sketches/core-loop/tests/ace_arena_release_test.gd
- sketches/core-loop/tests/ace_export_path_test.gd
- sketches/core-loop/tests/ace_fight_floor_test.gd
- sketches/core-loop/tests/ace_gentle_break_window_test.gd
- sketches/core-loop/tests/ace_kept_packages_test.gd
- sketches/core-loop/tests/ace_lead_floor_test.gd
- sketches/core-loop/tests/ace_read_ahead_test.gd
- sketches/core-loop/tests/ace_restart_state_test.gd
- sketches/core-loop/tests/ace_stage_window_grid_test.gd
- sketches/core-loop/tests/ace_tracks_test.gd
- sketches/core-loop/tests/achievement_beat_test.gd
- sketches/core-loop/tests/achievement_fill_test.gd
- sketches/core-loop/tests/achievement_fragment_test.gd
- sketches/core-loop/tests/achievement_refresh_test.gd
- sketches/core-loop/tests/achievement_roundtrip_test.gd
- sketches/core-loop/tests/active_flashes_test.gd
- sketches/core-loop/tests/active_glass_lance_test.gd
- sketches/core-loop/tests/active_lift_pulse_test.gd
- sketches/core-loop/tests/active_offers_test.gd
- sketches/core-loop/tests/active_quake_test.gd
- sketches/core-loop/tests/active_rockets_test.gd
- sketches/core-loop/tests/active_silo_test.gd
- sketches/core-loop/tests/active_torch_test.gd
- sketches/core-loop/tests/activities_camp_test.gd
- sketches/core-loop/tests/activities_pay_test.gd
- sketches/core-loop/tests/activities_test.gd
- sketches/core-loop/tests/activity_signpost_test.gd
- sketches/core-loop/tests/addon_load_test.gd
- sketches/core-loop/tests/aerial_reach_test.gd
- sketches/core-loop/tests/aim_mark_mount_test.gd
- sketches/core-loop/tests/air_preset_follow_test.gd
- sketches/core-loop/tests/alpha_bot_sweep_test.gd
- sketches/core-loop/tests/alpha_flow_run_test.gd
- sketches/core-loop/tests/alpha_posture_bands_test.gd
- sketches/core-loop/tests/alpha_posture_bands_w23_test.gd
- sketches/core-loop/tests/alpha_retry_continue_test.gd
- sketches/core-loop/tests/alpha_table_test.gd
- sketches/core-loop/tests/ambient_assets_test.gd
- sketches/core-loop/tests/ambient_homes_test.gd
- sketches/core-loop/tests/ambient_hook_test.gd
- sketches/core-loop/tests/ambient_palette_test.gd
- sketches/core-loop/tests/ambient_pool_test.gd
- sketches/core-loop/tests/ambient_sounds_test.gd
- sketches/core-loop/tests/ambient_view_test.gd
- sketches/core-loop/tests/answer_weights_test.gd
- sketches/core-loop/tests/app_shell_test.gd
- sketches/core-loop/tests/arc_mark_test.gd
- sketches/core-loop/tests/arena_ground_freed_test.gd
- sketches/core-loop/tests/arena_mind_dress_test.gd
- sketches/core-loop/tests/arena_posture_record_test.gd
- sketches/core-loop/tests/arena_stands_camp_test.gd
- sketches/core-loop/tests/arena_vx8_test.gd
- sketches/core-loop/tests/arena_waking_dress_test.gd
- sketches/core-loop/tests/armor_scrapless_spill_test.gd
- sketches/core-loop/tests/arrival_census_test.gd
- sketches/core-loop/tests/asset_capture_test.gd
- sketches/core-loop/tests/asset_registry_test.gd
- sketches/core-loop/tests/assist_sting_test.gd
- sketches/core-loop/tests/attachment_layer_test.gd
- sketches/core-loop/tests/attack_facts_enemy_test.gd
- sketches/core-loop/tests/attack_rows_test.gd
- sketches/core-loop/tests/attack_sheet_test.gd
- sketches/core-loop/tests/audio_achievement_test.gd
- sketches/core-loop/tests/audio_armor_test.gd
- sketches/core-loop/tests/audio_au2_voices_test.gd
- sketches/core-loop/tests/audio_bake_cancel_test.gd
- sketches/core-loop/tests/audio_bakes_ahead_test.gd
- sketches/core-loop/tests/audio_board_test.gd
- sketches/core-loop/tests/audio_call_in_test.gd
- sketches/core-loop/tests/audio_cue_resolution_test.gd
- sketches/core-loop/tests/audio_event_bank_test.gd
- sketches/core-loop/tests/audio_event_latency_test.gd
- sketches/core-loop/tests/audio_melodic_payoff_test.gd
- sketches/core-loop/tests/audio_momentum_join_test.gd
- sketches/core-loop/tests/audio_momentum_test.gd
- sketches/core-loop/tests/audio_music_layers_test.gd
- sketches/core-loop/tests/audio_music_picks_test.gd
- sketches/core-loop/tests/audio_music_rows_test.gd
- sketches/core-loop/tests/audio_pick_slots_test.gd
- sketches/core-loop/tests/audio_pool_small_test.gd
- sketches/core-loop/tests/audio_quit_settle_test.gd
- sketches/core-loop/tests/audio_rescue_test.gd
- sketches/core-loop/tests/audio_row_coverage_test.gd
- sketches/core-loop/tests/audio_stinger_beat_test.gd
- sketches/core-loop/tests/audio_title_summary_test.gd
- sketches/core-loop/tests/audio_v3_bank_test.gd
- sketches/core-loop/tests/audio_worlds_test.gd
- sketches/core-loop/tests/authored_nemesis_packs_test.gd
- sketches/core-loop/tests/auto_pause_test.gd

**Searches it ran.**
- Slice list: `git ls-tree --name-only 80ed26881 -- sketches/core-loop/tests/ | grep -P '^sketches/core-loop/tests/a[^/]*\.gd$'` printed 93 .gd files (each also has a .gd.uid, which is not touched).
- `git grep -c -P '^\s*#' 80ed26881 -- 'sketches/core-loop/tests/a*.gd'` printed 91 files and 1181 lines. With `'^#'` (column 0 only) it printed 87 files and 828 lines.
- Codemod dry run on a scratch archive (scripts, package.json and sketches/core-loop/{src,tools,tests}): `node scripts/strip-comments.mjs --dry-run <93 files>` exited 0, refused 0 files and would delete 1173 comments in 90 files. The three files with nothing to delete are anim_tell_fit_test.gd, attack_budget_test.gd (which has only its `# smoke:` header) and audio_cue_clip_pin_test.gd.
- Judge classification (readComments from scripts/lib/comment-lines.mjs over the 93 files): 1173 'other', 12 'machine' and 0 'quirk'. Of the 'other' comments, 4 are trailing rather than whole-line, all in attachment_layer_test.gd (lines 27, 29, 30, 32). 1173 + 12 - 4 = 1181 matches the grep exactly, so no line starting with `#` sits inside a string.
- The 12 kept machine lines are all at line 1 or 2. `# smoke:` (godot-test-runner.mjs isBot, SOLO, BOTS, FIXED_FPS and TIMEOUT markers, read only in the first 5 lines at column 0) is in ace_read_ahead, achievement_fragment, activities, alpha_bot_sweep, alpha_flow_run, alpha_posture_bands, alpha_posture_bands_w23, arrival_census, attack_budget, audio_bake_cancel and audio_momentum. `# fast-lane sources:` (sketch-fast.mjs namesOf) is in active_flashes_test.gd line 2.
- `git grep -n -P '#\s*(smoke|lint|fast-lane|---)'` over the slice: besides the 12 headers there are about 50 `# --- section ---` dividers (active_*, activities_test, ambient_palette_test). They match neither `# --- .*P-C` nor `# --- end `, the only `# ---` forms the judge keeps. PilotBlocks.ids (tests/support/pilot_blocks.gd) reads only src/core/achievements.gd and src/core/cosmetics.gd, so the dividers are not tool-read. The slice has no `# lint:` line, and `@warning_ignore`, `@tool`, `platform_pin`, `sinf` and `cosf` appear 0 times.
- Readers checked: sketches/core-loop/tools/test_batch_driver.gd parses no comment marker (its only `#` lines are its own quirk note at 135-136). scripts/lib/godot-test-runner.mjs batchable() runs on codeOf(). scripts/sketch-fast.mjs indexes through codeOf() and keeps machine headers. scripts/sketch-lint.mjs codeLines() drops `#` lines, and L15 strips trailing `#`. The lint baseline entries for slice files (L15 counts active_torch 2, activities_camp 1 and audio_momentum 1; L19 keys arena_posture_record and attack_facts_enemy) count code only.
- `node scripts/sketch-fast.mjs --comment-readers` on the scratch text tree (3211 .gd/.tscn/.tres/.godot/.cfg/.json/.gdshader files) exited 1 with '18 of 1617 tests read differently'. None of the 18 starts with 'a', and all 93 slice tests print 'same'. After applying the codemod it still prints 18 of 1617, so `sketch-fast.test.mjs`'s CLI expectation does not change.
- Codemod applied on scratch: diff against the base copy shows 1259 lines removed and 4 added. The only non-comment, non-blank lines that changed are the 4 attachment_layer_test.gd constants losing trailing comments. A second `--dry-run` would delete 0.
- Self-source and hash reads: `git grep -n -P 'source_code|get_script\(\)'` over the slice printed 5 hits, none reading its own text (attack_budget_test.gd:152 writes a stub script's source_code). No sha256 or md5 pin anywhere reads a tests/a*.gd file. The md5 in attack_facts_enemy_test.gd:412 hashes runtime timeline output.
- Callers by path: `git grep -n -P 'res://tests/(<93 names>)\.gd'` printed arrival_census_test.gd:14 (its own path, used to spawn children), audio_pool_small_test.gd:68 (spawns itself), fua_rescue_identifier_test.gd:4 (load + get_script_constant_map, constants only), alpha_posture_bands_w23_test.gd:7 (preloads alpha_posture_bands_test.gd for REACH_SKIPPER_S, code) and tools/posture_sweep.md (command lines).
- Whole-tree SourceScan scanners whose roots include res://tests: every_script_compiles_test, test_tool_owners_test, unit/bmb_seams_case, unit/code_citations_case, unit/combat_helper_owners_case, unit/mesh_fx_owners_case and unit/world_reach_ins_case. Each pins either `[]`, a declaration-anchored pattern or a dict with no a* key, so deleting comments can only remove matches. code_citations_case's `_missing` already refuses names found only in comments, and its plants name no a* file.
- Line citations into slice files: `git grep -n -P '\ba[a-z0-9_]*_test\.gd(:|#L)\d+'` printed design-v3/wardens/swarm.md:176 (`alpha_posture_bands_w23_test.gd:27`, `alpha_posture_bands_test.gd:32`), pilots/tally.md:343 and pilots/tarn.md:383 (`:25` in w23), park/stages/4-park_sinkhole.md:436 (pinned as history in unit/code_citations_case.gd HISTORY), and frozen survey pages under structure-sweep plus docs/decisions.tsv. At the tip, w23 line 25 is a comment, line 26 is PILOTS, line 27 is WORLDS and line 28 is WARDEN_BAND_S, and alpha_posture_bands_test.gd:32 is a comment. All four citations are already stale before T28.
- Quirk candidates: `node scripts/strip-comments.mjs --candidates` printed 48 lines naming engine, headless, Godot, ffmpeg and similar words. Reading each in context, two are true outside-Godot quirks: ambient_assets_test.gd:138 (Godot front faces wind clockwise) and arena_waking_dress_test.gd:59-60 (headless server reads instance transforms as identity). activities_test.gd:492 (Light3D freed on stage change segfaults 4.7.2 Forward+) is already owned by the quirk at src/presentation/world_look.gd:541 and lint rule L6 (sketch-lint.mjs lintL6), so it goes. The rest describe the test or the game's own rules, or are fixture provenance (the ffmpeg 'Made with' lines in ace_arena_release_test.gd:23 and ace_fight_floor_test.gd:21 for tests/fixtures/ace_stub/tone.ogg).

**Parts.**
- **1. Tag the two quirk notes (one commit).** Prefix two existing comment lines with `quirk: ` and change nothing else. sketches/core-loop/tests/ambient_assets_test.gd line 138 becomes `# quirk: Godot front faces wind clockwise, so the cross product points against the outward normal.` In sketches/core-loop/tests/arena_waking_dress_test.gd, line 59 becomes `# quirk: The headless server returns identity for instance reads. Check the setter inputs`. Line 60 stays as it is, and the judge keeps it as a continuation because line 59 does not end in . ! or ?. I checked this on a scratch copy: the judge classified lines 138, 59 and 60 as 'quirk'. No new comment text is added, so `added-comments.mjs` should see only these modified lines.
- **2. Run the codemod over the slice (one commit).** From sketches/.. (the repo root), run `node scripts/strip-comments.mjs` with the 93 explicit `sketches/core-loop/tests/a*.gd` paths. Do not pass the folder, which would strip every test. Put the command in a small script under artifacts/local/ because the writer rules forbid globs and `$(...)` in one line. Expected output: 1170 deleted (1173 minus the 3 tagged lines) in 90 of 93 files, 0 refused. It keeps the 12 machine headers and the 3 quirk lines. attachment_layer_test.gd loses 4 trailing comments, including its `.md:95` pointer, and its 2 whole-line `.md` pointers at lines 12 and 14. Commit message: what was stripped and that the code tokens are identical.
- **3. Prove no code changed.** (a) `node scripts/token-diff.mjs --base <base>` (or `npm run check:token-diff -- <base>`) prints `token-diff: identical`. It also normalizes the `# smoke:` headers, so a lost or moved header would show. (b) `node scripts/strip-comments.mjs --dry-run <the 93 paths>` prints a total of 0 to delete in every file. (c) `git diff --numstat <base> -- sketches/core-loop/tests` lists only the 90 slice files, each with 0 added lines, except attachment_layer_test.gd (4 added: the constants without their trailing comments), ambient_assets_test.gd (1) and arena_waking_dress_test.gd (1). (d) `node scripts/sketch-fast.mjs --comment-readers` still prints `18 of 1617` and every tests/a*.gd row prints `same`. Paste all four into the pull request text.
- **4. Pull request text.** Record the three reasons a reader might miss. First, activities_test.gd:492's Light3D crash note is owned by world_look.gd:541 and lint L6. Second, the deleted ffmpeg recipe for tests/fixtures/ace_stub/tone.ogg is `ffmpeg -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=2" -ac 2 -c:a libvorbis -q:a 0 tone.ogg`, and it stays in git history. Third, the dated band history in alpha_posture_bands_test.gd and alpha_posture_bands_w23_test.gd stays in git history and in tools/posture_sweep.md and docs/decisions.tsv. Also name the codemod and that it is the same one T11 and T23 ran.

**Left, with reasons.**
- Leave design-v3/wardens/swarm.md:176, pilots/tally.md:343 and pilots/tarn.md:383 alone. Their line citations into the band tests (`:25`, `:27`, `:32`) are already stale at the tip, so fixing them belongs with the line-pointer work (LEAD-350/D12 family, or a new lead), not this codemod slice. Report them as a new lead: they cite `alpha_posture_bands_w23_test.gd:25/:27` and `alpha_posture_bands_test.gd:32`, and those lines become further off after T28. Citing the names PILOTS and WARDEN_BAND_S would end the drift.
- Leave park/stages/4-park_sinkhole.md:436 and the HISTORY entry `4-park_sinkhole.md tests/alpha_posture_bands_w23_test.gd:27` in tests/unit/code_citations_case.gd. It is a ruled history token. The test pins the token, not the line content, and it stays green.
- Leave the design pages' convention 're-pin with a dated header' (pilots/rivet.md:357, tally.md:343, tarn.md:383, cannon.md, kest.md, sable.md, CUSTOMIZE.md, ROSTER-LOOK.md:432, park stages 2, 5 and 6, and others). It is project-wide and contradicts CONTRIBUTING's comment rule regardless of this slice. Report it as a new lead for the last LEAD-170 slice (the no-list lint rule), which will make every new dated header fail.
- Leave sketches/core-loop/tests/fixtures/ace_stub (no README added). A fixture provenance note is not a tool-read header or quirk, and the PR text keeps the recipe.
- Leave audio_bakes_ahead_test.gd:7-8 ('Headless frames run unpaced') untagged. WAIT_FRAMES and lint L1 already carry the rule, and it explains a tuning choice rather than code that would look wrong.
- Do not touch scripts/sketch-fast.mjs or scripts/sketch-fast.test.mjs. The 18 comment-reader differences are all outside this slice, so the CLI test's expected exit status stays 1. T25 owns sketch-fast.mjs.
- Do not run the four bot-marked tests (alpha_bot_sweep, alpha_posture_bands, alpha_posture_bands_w23, arrival_census, at 1200 to 1800 s each). The plain sketch:fast call routes them to bot shards. Token identity is the proof for a comment-only change.

**Done looks like.** The 90 slice files hold no comment except the 12 machine headers (11 `# smoke:` at line 1 and `# fast-lane sources:` at active_flashes_test.gd:2) and 3 `# quirk:` lines (ambient_assets_test.gd and arena_waking_dress_test.gd). `strip-comments.mjs --dry-run` over the 93 files reports 0 left and 0 refused. `token-diff` against the base reports identical. `--comment-readers` still reports 18 of 1617 with every a* test 'same'. The plain `npm run sketch:fast -- --base origin/entropy/gate` call, the extra `--test` call, `npm run sketch:lint` and the pre-push hook are green, or a red is shown red on base too (known: aerial_reach_test and audio_bake_cancel_test flakes, arrival_census_test red on Linux, per KNOWN-FAILING.tsv). The draft PR against entropy/gate carries the proofs and the three recorded reasons.

**Focused tests.**
- Plain call: `npm run sketch:fast -- --base origin/entropy/gate`. It picks the 90 changed tests themselves; alpha_posture_bands_test.gd is also reached through alpha_posture_bands_w23_test.gd's preload, and the four bot tests go to shards.
- One extra call: `npm run sketch:fast -- --base origin/entropy/gate --base-check --test unit_suite_test --test every_script_compiles_test --test test_tool_owners_test`. These whole-tree scanners read tests/ raw text through tests/support/source_scan.gd, and a tests-only change does not pick them (G12 picks folder scanners only for changed src/ or tools/ scripts).
- `npm run sketch:lint`
- `node scripts/token-diff.mjs --base <base>` must print identical.
- `node scripts/strip-comments.mjs --dry-run <93 paths>` must report 0 to delete.
- `node scripts/sketch-fast.mjs --comment-readers` must still report 18 of 1617, with every tests/a*.gd row 'same'.

**Risks.**
- File-level overlap with T27 (LEAD-260, bare `FAIL label` prints). In this slice, asset_registry_test.gd:43, audio_board_test.gd:51 and audio_music_layers_test.gd:118 print `FAIL label` with no brackets and are likely in T27's list. T27 changes print lines and T28 deletes comment lines, so git conflicts only where hunks touch. Since the codemod is idempotent and takes seconds, T28 should land after T27. On a conflict, take T27's side and rerun the codemod over the 93 paths.
- File-level overlap with D12 (LEAD-350, `.md` line pointers in code and data). attachment_layer_test.gd lines 12, 14 and 27 are the only slice `.md` line pointers, and all three are comments T28 deletes. D12 should leave that file to T28, or T28 lands first. Either way D12's count of test pointers drops by 3.
- Possible overlap with C22 (rest of LEAD-307). activities_test.gd:601 and :604 call `_game.player._on_slammed(...)`. If C22 makes player_ball's `_on_slammed` public, it moves those two callers. The lines are not next to comments, so conflict is unlikely; land T28 after C22 or rerun the codemod. No slice file mentions cancel_attack or _parts (C23), and none touch G45/G46.
- No overlap with in-flight T25. T28 edits none of tree_bot_test.gd, seed_replay_test.gd, scripts/sketch-fast.mjs or scripts/ci/selection-mutation.test.mjs. selection-mutation.test.mjs pins picks for active_flashes_test.gd and app_shell_test.gd, which `--comment-readers` shows are unchanged once their comments go, and active_flashes_test.gd's `# fast-lane sources:` header is kept.
- Writer command shape: the rules forbid globs, `$(...)` and pipes in one command, so the 93-path codemod call and the numstat check belong in a script file under artifacts/local/. Pointing the codemod at the folder would strip all ~1617 tests.
- The plain sketch:fast call runs about 86 non-bot tests, including solo ones (ace_read_ahead, alpha_flow_run at about 10 min wall pace, audio_bake_cancel, audio_momentum, attack_budget). Expect 20 minutes or more, and follow the writer rules' nohup plus caffeinate wait.
- Tagging edits two comment lines. The coordinator's added-comments.mjs may list them as added, and they should classify as 'quirk'.

**Not settled.**
- T27's exact file list. LEAD-260 says 'about 39 tests' but does not name them. My grep for per-check prints that put FAIL before the label found asset_registry_test.gd, audio_board_test.gd and audio_music_layers_test.gd in this slice. Confirm against T27's scope.
- Whether C22 renames player_ball's `_on_slammed`. LEAD-307 lists `_on_slammed` among src/combat's string reaches, and I did not check which object those reaches target.
- Whether the Gate wants the two quirk tags or a strict strip-all. Tagging follows the T11 precedent and the CONTRIBUTING rule. Stripping all leaves less, and the headless MultiMesh quirk is already tagged in src (scatter.gd, set_dressing.gd, tools/qa/snag_probe.gd).
- Whether the stale design-page line citations (swarm.md, tally.md, tarn.md) and the project-wide 'dated header' re-pin convention should become new pool leads now, or be folded into LEAD-350 and the last LEAD-170 slice. I did not check whether a pool row already covers them.
- I did not run Godot. Every conclusion comes from reading, the judge, the codemod's token guard and `--comment-readers` on a scratch archive.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Proof (c) is wrong as written. The scout says `git diff --numstat <base>` shows 0 added lines in every slice file except attachment_layer_test.gd (4), ambient_assets_test.gd (1) and arena_waking_dress_test.gd (1). I applied the codemod on a scratch git copy and ran `git diff --numstat HEAD~1 | awk '$1>0'`. It printed `1 23 sketches/core-loop/tests/asset_registry_test.gd` as well as `4 23 attachment_layer_test.gd`. The asset_registry line is git's alignment showing one blank line (`+`) after `extends SceneTree`, where line 3 used to sit between two comment blocks, not a content change. A writer following proof (c) to the letter would report it as a failure. Use this proof instead: `git diff -U0 <base> -- sketches/core-loop/tests` with `grep -P '^\+[^+]'` prints exactly the 4 attachment_layer constants plus the 2 tagged quirk lines, and `grep -P '^-[^-]'` with `grep -v -P '^-\s*#'` prints only those 4 constants with their old trailing comments. I measured 4 such lines and 1 blank `+` line before tagging.
- The arena_waking_dress_test.gd tag breaks the CONTRIBUTING rule. CONTRIBUTING.md line 75 says a kept quirk note 'is one sentence', and a further sentence takes its own tag. The scout's plan tags line 59 and relies on the continuation rule to keep line 60. That keeps the two-sentence note 'The headless server returns identity for instance reads. Check the setter inputs together with the live scene transforms; rendered placement needs the GPU capture.' Its second sentence explains the test, so it is not a quirk. A rule-abiding edit that also leaves less: cut line 59 to `# quirk: The headless server returns identity for instance reads.` by deleting ' Check the setter inputs', which adds no text. The codemod then deletes line 60 as 'other'. I checked this on scratch: the codemod kept only that line and deleted 3 lines in that file.
- The expected codemod total changes with that fix: it deletes 1171, not 1170. The base dry run sums to 1173 in 90 files. Two lines are tagged, and line 60 goes. Also note that the codemod prints one 'total <path>: deleted N in 1 of 1 files' line for each path argument, not one grand total, so the writer has to add up the 93 lines (or check that every line reads 0 on the second dry run).

**Overlap with the unit in flight.**
- T25 (in flight): no file overlap. T28 touches none of tests/tree_bot_test.gd, tests/seed_replay_test.gd, scripts/sketch-fast.mjs or scripts/ci/selection-mutation.test.mjs. On the stripped scratch tree, selection-mutation.test.mjs, sketch-fast.test.mjs, godot-test-runner.test.mjs and sketch-lint.test.mjs show the same pass/fail set as on base: 230/232 pass, and the 2 that fail need files outside my scratch copy (TADR-014, the is-main helper check). selection-mutation pins picks for active_flashes_test.gd and app_shell_test.gd, and `--comment-readers` reports both as `same`.
- T27 (candidate, LEAD-260): the row names no files. In the slice, three checks print `FAIL label` with no brackets: asset_registry_test.gd:43 (`print("%s %s" % ["PASS" if ok else "FAIL", label])`), audio_board_test.gd:51 and audio_music_layers_test.gd:118. `git grep` for print("FAIL or "FAIL" + found no other shape in the slice. These are print lines, not comments, so they do not touch T28's hunks. The nearest is asset_registry, where T27 edits line 43 and T28 deletes 46-48 (my inference: not adjacent, so no textual conflict). Land T28 after T27, or rerun the idempotent codemod over the 93 paths after a merge.
- D12 (candidate, LEAD-350): attachment_layer_test.gd lines 12, 14 and 27 are the only `.md` line pointers in the slice, and all three are comments T28 deletes. D12 must leave that file alone; otherwise D12 rewrites pointers that T28 then deletes. Land T28 before D12, or exclude tests/a*.gd from D12's brief.
- C22 (candidate, the rest of LEAD-307): no overlap. LEAD-307's `_on_slammed` reach is src/combat/rivet_kit.gd:1457-1458 (`enemy.has_method("_on_slammed")` / `enemy._on_slammed`), which targets the enemy handlers in burrower.gd, pit_jaw.gd and orbital_satellites.gd. activities_test.gd:601 and :604 call `_game.player._on_slammed`, which is player_ball.gd:1306 and not a src/combat reach. Only if C22 also renamed player_ball's handler would it move those two lines.
- C23, G45, G46: no slice file names `_parts`, cancel_attack, model-receipts or card-number pins, so there is no overlap.

**The plan the check recommends.** Keep the scout's plan with two changes. (1) Tag ambient_assets_test.gd:138 as written, but make arena_waking_dress_test.gd:59 a one-sentence quirk, `# quirk: The headless server returns identity for instance reads.`, by deleting the trailing ' Check the setter inputs'. Line 60 then goes with the codemod. This obeys CONTRIBUTING's one-sentence rule and keeps 2 tagged lines instead of 3. (2) Replace proof (c)'s numstat expectation with the -U0 added/removed-line check above. Everything else holds. These all check out on a scratch archive of 80ed26881: the codemod refuses 0 files, deletes 1173 comments in 90 files and is idempotent. `token-diff --base HEAD~1` prints `token-diff: identical`. `sketch-lint` prints the same `0 findings` and the same baseline counts on base and head. `--comment-readers` prints `18 of 1617` on both, with all 93 slice rows `same`. The 12 machine headers stay at lines 1-2. Strict strip-all, with no tags at all, would leave even less, but it would contradict the CONTRIBUTING rule for true engine quirks. Order: T27, then T28, then D12.

**What the brief must carry.**
- Give the exact arena_waking_dress_test.gd:59 edit: delete ' Check the setter inputs' and prefix `quirk: `, so the line reads `\t\t# quirk: The headless server returns identity for instance reads.`. Leave line 60 for the codemod to delete. Tag ambient_assets_test.gd:138 by prefixing `quirk: ` only. Both edits go in their own commit before the codemod commit.
- Expected codemod result: 1171 deleted across 90 files, 0 refused. Output is one 'total' line per path, so sum them. A second `--dry-run` over the 93 paths must show 'would delete 0' on every total line.
- Replace numstat proof (c) with: `git diff -U0 <base> -- sketches/core-loop/tests` shows exactly 6 added non-blank lines (`^\+[^+]`): the 4 attachment_layer_test.gd constants (SHARE_SPREAD_MAX, DAMAGE_PERK, RATE_PERK, SHARED_CHECKS) and the 2 `# quirk:` lines. Every removed non-blank line is a `#` comment except those 4 constants' old forms. Expect one blank `+` line in asset_registry_test.gd from git alignment, which is not a content change.
- token-diff compares the base with the working tree (`token-diff: identical (<base> vs working)`), so run it from a clean checkout at the head commit.
- Pass the 93 explicit paths, never the tests folder (a folder strips about 1617 tests). Generate the list from `git ls-tree --name-only <base> -- sketches/core-loop/tests/` filtered to `^sketches/core-loop/tests/a[^/]*\.gd$` and write it into a script under artifacts/local/, because the writer rules forbid $(...), pipes and globs in one command.
- State the landing order: T28 after T27 (asset_registry_test.gd, audio_board_test.gd and audio_music_layers_test.gd are likely T27 files; on a conflict, take T27's side and rerun the codemod) and before D12 (D12 must not rewrite attachment_layer_test.gd's three `.md` pointers, which T28 deletes).
- Keep the scout's extra call: `npm run sketch:fast -- --base origin/entropy/gate --base-check --test unit_suite_test --test every_script_compiles_test --test test_tool_owners_test`. These whole-tree scanners (SourceScan roots include res://tests) are not picked for a tests-only change. Do not run the 4 bot-marked tests alone.
- Pull request text must record: activities_test.gd:492's Light3D note is owned by `# quirk:` at src/presentation/world_look.gd:541 and lint L6. The ffmpeg recipe for tests/fixtures/ace_stub/tone.ogg (ace_arena_release_test.gd:23 and ace_fight_floor_test.gd:21) is quoted verbatim. asset_registry_test.gd's SCRAPKEEP_AB_MEASURE note is still documented in sketches/core-loop/DESIGN-NOTES.md. The dated band headers stay in git history and tools/posture_sweep.md.
- Report as new leads; do not edit them in T28: design-v3/wardens/swarm.md:176, pilots/tally.md:343 and pilots/tarn.md:383 cite stale lines (`alpha_posture_bands_w23_test.gd:25/:27`, `alpha_posture_bands_test.gd:32`). These pages also tell readers the band tests carry a 'dated header', and that header goes with T28: wardens/mind.md:168, wardens/reactor.md:128, wardens/swarm.md:170, design-v3/PARK.md:502 and park/stages/3-park_pit.md. None of these pages is in scripts/ci/dated-records.json. Leave the code_citations_case.gd HISTORY token as it is.
