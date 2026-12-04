# Scope of unit T29, round 58

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T29: strip explanatory comments from the top-level Godot tests whose names start with "b" (LEAD-170, next tests slice after T28)

**Why.** At tip 0367db836, 139 top-level files match sketches/core-loop/tests/b*.gd. One of them is brindle_rim_throw_test.gd, which C22 owns because it calls `_knocked_speed`/`_on_player_hit`, so the slice is the other 138. Those 138 hold 1998 whole-line `#` lines in 133 files, plus 3 trailing comments. brindle_rim_throw adds 34, giving the brief's 2032. I ran `scripts/strip-comments.mjs --dry-run` on a scratch copy over the 138 paths. It refuses 0 files and would delete 1962 comments in 128 of the 138 files. The judge (readComments) classifies them as 1959 whole-line 'other', 3 trailing 'other' and 39 'machine'; 1959 + 39 = 1998 matches the grep exactly, so no `#` line sits inside a string. I applied it on a scratch git copy. It changes 128 files with 3 insertions and 2077 deletions: 1959 comments, 115 blank lines it collapses, and 3 code lines that lose a trailing comment. `token-diff --base HEAD` prints `identical`. A second dry run deletes 0 in every file. `sketch-lint --sketch core-loop` gives the same output on both trees: 0 findings and the same baseline counts. Three Node test files (sketch-fast.test.mjs, ci/selection-mutation.test.mjs and lib/godot-test-runner.test.mjs) pass 119 of 119 on both trees. `--comment-readers` drops from 18 to 15 of 1617. Three slice tests (beacon_open_level, bubble_gives_way, buff_ledger) go from DIFFERS to same: words in comments ("warm", "cold", "warm-batch") made batchableText(raw) false. The runner already batches them through the code-only batchable(), so how they run does not change. Every other slice row is 'same'. No quirk tag is needed. Every 'outside' candidate is already owned by a `# quirk:` in src, is the game's own rule, or is a rule a check label already states. So this is simpler than T28: one codemod commit with no hand edits. It is about 1.4 times T28's size but the same mechanical work. The sketch-fast dry run estimates the plain call at 121 tests (16 solo), about 1033 s at width 9, which fits one writer session, so I do not split it.

**Files it would change.**
- sketches/core-loop/tests/bake_look_test.gd
- sketches/core-loop/tests/bake_warm_test.gd
- sketches/core-loop/tests/baked_bracket_reach_test.gd
- sketches/core-loop/tests/balance_report_old_record_test.gd
- sketches/core-loop/tests/ball_inside_body_test.gd
- sketches/core-loop/tests/ball_looks_test.gd
- sketches/core-loop/tests/band_lead_run_start_test.gd
- sketches/core-loop/tests/bay_map_limit_test.gd
- sketches/core-loop/tests/beacon_colour_test.gd
- sketches/core-loop/tests/beacon_open_level_test.gd
- sketches/core-loop/tests/bindings_table_test.gd
- sketches/core-loop/tests/blazing_cache_test.gd
- sketches/core-loop/tests/body_run_warning_test.gd
- sketches/core-loop/tests/boot_card_test.gd
- sketches/core-loop/tests/boss_brindle_read_test.gd
- sketches/core-loop/tests/boss_bughunt_test.gd
- sketches/core-loop/tests/boss_charge_tear_test.gd
- sketches/core-loop/tests/boss_clip_isolation_test.gd
- sketches/core-loop/tests/boss_codex_detectors_test.gd
- sketches/core-loop/tests/boss_contract_test.gd
- sketches/core-loop/tests/boss_dress_test.gd
- sketches/core-loop/tests/boss_fixwave_test.gd
- sketches/core-loop/tests/boss_flow_test.gd
- sketches/core-loop/tests/boss_lead_line_test.gd
- sketches/core-loop/tests/boss_momentum_test.gd
- sketches/core-loop/tests/boss_music_sections_test.gd
- sketches/core-loop/tests/boss_phase_hold_test.gd
- sketches/core-loop/tests/boss_pickup_asset_test.gd
- sketches/core-loop/tests/boss_plate_test.gd
- sketches/core-loop/tests/boss_posture_test.gd
- sketches/core-loop/tests/boss_prompt_test.gd
- sketches/core-loop/tests/boss_ring_drive_test.gd
- sketches/core-loop/tests/boss_scaling_test.gd
- sketches/core-loop/tests/boss_spill_cogs_test.gd
- sketches/core-loop/tests/boss_telegraph_test.gd
- sketches/core-loop/tests/boss_weak_crew_record_test.gd
- sketches/core-loop/tests/boss_weak_crew_test.gd
- sketches/core-loop/tests/boss_weak_parts_test.gd
- sketches/core-loop/tests/boss_weak_points_test.gd
- sketches/core-loop/tests/boss_weak_visuals_test.gd
- sketches/core-loop/tests/bot_basin_exit_test.gd
- sketches/core-loop/tests/bot_brindle_rings_test.gd
- sketches/core-loop/tests/bot_brindle_short_test.gd
- sketches/core-loop/tests/bot_cadence_band_test.gd
- sketches/core-loop/tests/bot_chain_hand_test.gd
- sketches/core-loop/tests/bot_charge_read_test.gd
- sketches/core-loop/tests/bot_charge_recover_test.gd
- sketches/core-loop/tests/bot_completionist_repeat_test.gd
- sketches/core-loop/tests/bot_dig_breach_test.gd
- sketches/core-loop/tests/bot_explore_by_test.gd
- sketches/core-loop/tests/bot_explorer_activities_test.gd
- sketches/core-loop/tests/bot_explorer_camp_path_test.gd
- sketches/core-loop/tests/bot_fairness_baseline_test.gd
- sketches/core-loop/tests/bot_fairness_world_test.gd
- sketches/core-loop/tests/bot_flume_exit_test.gd
- sketches/core-loop/tests/bot_flume_gate0_test.gd
- sketches/core-loop/tests/bot_frame_split_test.gd
- sketches/core-loop/tests/bot_gate_leg_limit_test.gd
- sketches/core-loop/tests/bot_hands_flag_test.gd
- sketches/core-loop/tests/bot_harpoon_bites_count_test.gd
- sketches/core-loop/tests/bot_highdraft_lift_test.gd
- sketches/core-loop/tests/bot_isle_stage5_test.gd
- sketches/core-loop/tests/bot_latch_arm_test.gd
- sketches/core-loop/tests/bot_park_stage3_break_test.gd
- sketches/core-loop/tests/bot_park_trace_repeat_test.gd
- sketches/core-loop/tests/bot_plant_climb_test.gd
- sketches/core-loop/tests/bot_plants_test.gd
- sketches/core-loop/tests/bot_posture_boss_test.gd
- sketches/core-loop/tests/bot_relay_stake_test.gd
- sketches/core-loop/tests/bot_repeat_test.gd
- sketches/core-loop/tests/bot_rogue_rib_test.gd
- sketches/core-loop/tests/bot_run_end_test.gd
- sketches/core-loop/tests/bot_shed_chase_test.gd
- sketches/core-loop/tests/bot_six_demolitions_caster_test.gd
- sketches/core-loop/tests/bot_six_pilots_test.gd
- sketches/core-loop/tests/bot_six_remembered_cannon_test.gd
- sketches/core-loop/tests/bot_six_runner_gunner_test.gd
- sketches/core-loop/tests/bot_six_tally_test.gd
- sketches/core-loop/tests/bot_six_tarn_test.gd
- sketches/core-loop/tests/bot_skill_bar_test.gd
- sketches/core-loop/tests/bot_sling_drop_test.gd
- sketches/core-loop/tests/bot_stub_boss_test.gd
- sketches/core-loop/tests/bot_switch_replay_test.gd
- sketches/core-loop/tests/bot_wall_side_test.gd
- sketches/core-loop/tests/bot_world_arrivals_test.gd
- sketches/core-loop/tests/bot_worst_window_test.gd
- sketches/core-loop/tests/bowl_approach_test.gd
- sketches/core-loop/tests/breach_attack_test.gd
- sketches/core-loop/tests/breach_plate_test.gd
- sketches/core-loop/tests/brindle_arena_ahead_test.gd
- sketches/core-loop/tests/brindle_arrival_view_test.gd
- sketches/core-loop/tests/brindle_beats_test.gd
- sketches/core-loop/tests/brindle_body_follows_hull_test.gd
- sketches/core-loop/tests/brindle_bowl_spill_test.gd
- sketches/core-loop/tests/brindle_charge_turn_test.gd
- sketches/core-loop/tests/brindle_death_test.gd
- sketches/core-loop/tests/brindle_defeat_cutaway_test.gd
- sketches/core-loop/tests/brindle_fall_place_test.gd
- sketches/core-loop/tests/brindle_flume_ride_sounds_test.gd
- sketches/core-loop/tests/brindle_heavy_ram_test.gd
- sketches/core-loop/tests/brindle_held_bank_test.gd
- sketches/core-loop/tests/brindle_pad_bake_test.gd
- sketches/core-loop/tests/brindle_phase_preview_test.gd
- sketches/core-loop/tests/brindle_plates_read_test.gd
- sketches/core-loop/tests/brindle_reel_test.gd
- sketches/core-loop/tests/brindle_scuttle_hint_test.gd
- sketches/core-loop/tests/bubble_gives_way_test.gd
- sketches/core-loop/tests/buff_ledger_test.gd
- sketches/core-loop/tests/build_arena_retry_shell_test.gd
- sketches/core-loop/tests/build_behaviour_test.gd
- sketches/core-loop/tests/build_bughunt_test.gd
- sketches/core-loop/tests/build_catalogue_test.gd
- sketches/core-loop/tests/build_charge_layers_test.gd
- sketches/core-loop/tests/build_clock_test.gd
- sketches/core-loop/tests/build_codex_test.gd
- sketches/core-loop/tests/build_compaction_test.gd
- sketches/core-loop/tests/build_fabricator_test.gd
- sketches/core-loop/tests/build_frost_test.gd
- sketches/core-loop/tests/build_gate_props_test.gd
- sketches/core-loop/tests/build_gate_seam_test.gd
- sketches/core-loop/tests/build_magnet_test.gd
- sketches/core-loop/tests/build_parts_test.gd
- sketches/core-loop/tests/build_readout_words_test.gd
- sketches/core-loop/tests/build_shell_window_run_reset_test.gd
- sketches/core-loop/tests/build_stamp_test.gd
- sketches/core-loop/tests/build_synergy_test.gd
- sketches/core-loop/tests/burden_parts_test.gd
- sketches/core-loop/tests/burden_sweep_test.gd

**Searches it ran.**
- Slice list: `git ls-tree --name-only 0367db836 -- sketches/core-loop/tests/ | grep -P '^sketches/core-loop/tests/b[^/]*\.gd$'` printed 139 files. In-flight exclusion: `git grep -l -P '\b_knocked_speed\b|_on_player_hit' 0367db836 -- sketches/core-loop/tests` printed 24 files, and only brindle_rim_throw_test.gd starts with b (C22 owns it; it holds 34 comment lines, and a dry run would delete 34). No slice file is a T25 file. 138 files remain.
- `git grep -c -P '^\s*#' 0367db836 -- <138 paths>` printed 133 files and 1998 lines. With `'^#'` (column 0 only) it printed 132 files and 1537 lines.
- Codemod dry run on a scratch archive of the tip (scripts, package.json, sketches/core-loop without assets): `node scripts/strip-comments.mjs --dry-run <138 paths>` exited 0 and printed 138 'total' lines, one per path argument. They sum to 1962 to delete in 128 files, with 0 refused (no 'refused' line). These 10 files have nothing to delete: borderlands_look_test, boss_lead_line_brindle_ram_test, boss_lead_line_brindle_test, boss_lead_line_miniboss_test, boss_owners_test, bot_audio_clock_test, bot_fairness_test, bot_run_seed_test, bot_switch_defaults_test and burst_pin_test.
- Judge (readComments from scripts/lib/comment-lines.mjs) over the 138 files: 1959 whole-line 'other', 3 trailing 'other' and 39 'machine', with 0 'quirk' and 0 refused. The 3 trailing comments are boss_weak_parts_test.gd:474 ('# park it: ...'), bot_cadence_band_test.gd:834 ('# owed Depth 2 ...') and buff_ledger_test.gd:367 ('# duration 2.0 / 0.5 = 4.0 s >= 3.0 s').
- Kept machine headers (39, all at line 1 or 2): 38 `# smoke:` lines and `# fast-lane sources: res://src/presentation/display.gd` at bindings_table_test.gd:2. After the strip, 33 sit at line 1 and 6 at line 2, all inside the runner's MARKER_LINES = 5.
- Two `# smoke: timeout=` lines sit past line 5, so the runner (godot-test-runner.mjs MARKER_LINES = 5) never reads them: bot_shed_chase_test.gd:14 (`timeout=60s`) and brindle_bowl_spill_test.gd:10 (`timeout=150s`). The judge calls them 'other' and the codemod deletes them. Even if they were read, they would change nothing: limit = max(TIMEOUT_MS = 180 s, marker).
- Quirk candidates: `node scripts/strip-comments.mjs --candidates <138 paths>` printed 54 lines; most hits are the word 'driver' (the bot driver), 'engine' or 'headless' in an Evidence limit. Read in context: build_stamp_test.gd:45 (macOS .app layout) is owned by the quirk at src/core/build_stamp.gd:17. buff_ledger_test.gd:235 (wait one process_frame after setting Engine.time_scale) is owned by the quirk at src/game.gd:682. boss_lead_line_test.gd:353 (a hit stop keeps ticks at the real rate) is owned by src/combat/pack_pressure.gd:169. boot_card_test.gd:116 (headless never autoplays) is the game's own rule in title_stage.gd:121. bake_warm_test.gd:76 (the renderer learns of a node only when a frame is drawn) and boot_card_test.gd:51 (a headless window has no vsync to read) have no other quirk tag, but the check labels ('each kind's debris boxes stand through a drawn frame, the frame after its body alone'; 'the frame cap at LOAD_FPS') carry the rule. A wider grep (`'^\s*#.*\b(jolt|gltf|float32|json|rid\b|deferred|queue_free|locked|thread|segfault|crash|...)'`) found 10 lines, none an outside quirk.
- Applied on a scratch git copy: `git diff --shortstat` printed '128 files changed, 3 insertions(+), 2077 deletions(-)'. In `git diff -U0`, removed `^-\s*#` lines = 1959 and removed blank lines = 115. Added lines `^\+[^+]` are exactly the 3 code lines without their trailing comments, and added blank lines = 0. Removed non-blank, non-# lines are those 3 lines' old forms. `node scripts/token-diff.mjs --base HEAD` printed 'token-diff: identical (HEAD vs working)'. A second `--dry-run` printed 'would delete 0 in 0' on all 138 total lines.
- `node scripts/sketch-fast.mjs --comment-readers`: the base prints '18 of 1617' (slice rows that differ: beacon_open_level, bubble_gives_way and buff_ledger, each 'batch false/true', triggered by the comment words 'warm batch', 'cold open' and 'warm-batch' matching BATCH_SOLO). The stripped tree prints '15 of 1617', and every other line is unchanged. The runner already uses batchable() = batchableText(codeOf(...)) (sketch-fast.mjs:2174, sketch-smoke.mjs:586), so how those three tests run does not change.
- `node scripts/sketch-lint.mjs --sketch core-loop` gives the same last line on both trees: '0 findings, baseline entries L1=15 ... L15=124 ... L19=49 ... L24=4'. The baseline keys for slice files (L15 body_run_warning 5, bot_hands_flag 1, bot_relay_stake 4; L19 boss_pickup_asset; L24 bindings_table) count code only (codeLines drops `#` lines).
- `node --test scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs scripts/lib/godot-test-runner.test.mjs` passes 119 of 119 on both trees. The --comment-readers CLI test already expects `status === (total === 0 ? 0 : 1)`, so no test edit is needed. selection-mutation pins tests/boss_owners_test.gd, which has nothing to delete.
- Path callers: `git grep -n -P 'tests/(<138 names>)\.gd'` across the repo, without the frozen structure-sweep pages and docs/decisions.tsv, printed 217 lines: 135 in sketch-fast.timings.json and the rest code or prose naming files. Code callers are `extends` subclasses (boss_lead_line_{brindle,brindle_ram,miniboss}, boss_weak_crew_record, bot_six_{demolitions_caster,remembered_cannon,runner_gunner,tally,tarn}), self-spawned child runs (bot_basin_exit, bot_brindle_short, bot_dig_breach, bot_flume_exit, bot_flume_gate0, bot_highdraft_lift, bot_latch_arm, bot_world_arrivals) and scripts/challenge/lib.test.mjs:1134. That last one reads bot_fairness_test.gd text for a negative match, and that file is unchanged.
- Self-source and hash reads: `git grep -n -P 'source_code|get_script\(\)|sha256|md5|FileAccess\.get_file_as_string|SourceScan|source_scan'` over the slice printed 36 hits. None reads a tests/b*.gd file's text. bindings_table reads src/game.gd, intent.gd, player_ball.gd and chase_camera.gd. boss_pickup_asset hashes src/boss/boss.gd (BASE_LOGIC_SHA). boss_owners, boss_plate and brindle_flume_ride_sounds scan only src through SourceScan with `_t`/`t`. bot_park_trace_repeat's sha256 is over run traces.
- Section dividers: `'^\s*#\s*---'` matched 13 lines in 4 files. None is a `# --- P-C` or `# --- end` marker (comment-lines.mjs:39-52), and PilotBlocks (tests/support/pilot_blocks.gd) reads only src. No `# lint:`, `@warning_ignore`, `@tool` or platform_pin, sinf or cosf line is in the slice.
- Line citations into slice files: `git grep -n -P '\bb[a-z0-9_]*_test\.gd(:|#L)\d+'` printed 3 live pages: design-v3/pilots/rivet.md:356 (`tests/bot_six_pilots_test.gd:12-13`), pilots/tally.md:342 (`bot_six_tally_test.gd:1-7`) and pilots/tarn.md:382 (`:12-13`). The other hits are frozen structure-sweep survey pages listed in dated-records.json. Reading the name-only references found two more: pilots/sable.md:374 (`:2-3`, `:12-13`) and pilots/cannon.md:517 (`bot_six_pilots_test.gd`, `:1-7`). At the tip, lines 12-13 of bot_six_pilots_test.gd are the StageDefs and T preloads, and SEEDS/MIN_WINS sit at 17-18, so the pointers are already stale. After T29 they sit at 8-9 and lines 1-7 are no longer a comment header. bot_six_tally_test.gd shrinks to 6 lines. check-docs.mjs does not validate line numbers, and code_citations_case.gd scans only the park stage pages and JSON, so no check goes red.
- `.md` line pointers inside slice comments (LEAD-358's kind): `git grep -n -P '\.(md|tsv|json|gd|log)(:|#L)\d'` printed 5, all in comments T29 deletes: boss_dress_test.gd:18 (w10-arenas.md:33), bot_chain_hand_test.gd:4 (brief-r4.md:3-7), build_synergy_test.gd:183 (BIBLE.md:537), burden_parts_test.gd:13 and burden_sweep_test.gd:15 (scrolls-and-synergies.md:86).
- Facts held in comments, by count: `'^\s*#.*\b20\d\d-\d\d-\d\d'` matched 107 dated lines in 45 files, 'Evidence limit' 38 lines in 37 files, 'ruling xx' 8 lines in 7 files and 're-pin' 5 lines. I checked where the notable ones live: RIDE_SHARE_MIN (bot_latch_arm) is in project-guide/handoff/DECISIONS.md. The SWERVE_30_MAX open call on the miniboss's phase 2 slam (boss_lead_line_test.gd:65-68) is in BACKLOG.md MG-11 ('miniboss phase 2 slam 100 (open call; 45 degrees clears it)'). CHILD_CAP_S and the camper stop-tax projection (bot_skill_bar_test.gd:34-38) are in docs/decisions.tsv. BASE_LOGIC_SHA's purpose is in STRUCTURE-SWEEP.md rule 6 and DEEP-SWEEP.md:43. The skill-bar re-pins are in SKILL-BAR.md sections. The one practice I found only in comments is how a `# smoke:` timeout was set (1.5 times a measured solo PASS, rounded up to 10 s): bot_skill_bar_test.gd:2-3 and bot_chain_hand_test.gd here, and 4 more test files in later slices. `git grep '1\.5x|rounded up to 10'` finds it on no page.
- Pages describing comments: `git grep -i` for the slice names near 'header|comment|dated' found design-v3/SKILL-BAR.md:605 ('... pass or re-pin with dated headers'), a past work order on the bot_six tests and bot_skill_bar whose dated headers T29 deletes. The other hits (BACKLOG.md:6880, LESSONS.md:39, PLAY-FINDINGS.tsv:21, STRUCTURE-SWEEP.md:9) do not describe a slice comment.
- Candidate overlap: no slice file names set_cooldown_s, cross_synergy_count, _cross_counts, _micro_counts, note_micro, _trigger_tether_slam, INGOT_RARITY, INGOT_NAMES or tier_of (C24/LEAD-167): 0 hits. `SourceScan.<call>(self` in the slice (G47/LEAD-355): 0 hits. The G50 widget files are preloaded by 4 slice tests: boss_bughunt, boss_clip_isolation, boss_dress and boss_owners (BossModel, MindDress). borderlands_look_test (UiTokens) has nothing to delete.
- Selection dry run on the stripped scratch commit, `node scripts/sketch-fast.mjs --base HEAD~1 --dry-run`: '128 changed paths', then 'selected 121 tests (16 solo), about 1033s at width 9; 6 past the budget go to the staging full gate; 18 for the bot shards'. Deferred: boss_lead_line_brindle_ram, boss_lead_line_miniboss, boss_lead_line_brindle (t1), and presentation_random_lint, codex_coverage, enemy_catch_trap_asset (t3).
- KNOWN-FAILING.tsv rows for slice tests: bot_park_trace_repeat_test (flake), bot_stub_boss_test (flake), bot_chain_hand_test (red on main) and bot_completionist_repeat_test (red on main).

**Parts.**
- **1. Path list script.** Write artifacts/local/t29-strip.sh (git ignores it), naming the 138 explicit paths. Build the list from `git ls-tree --name-only <base> -- sketches/core-loop/tests/`, filtered to `^sketches/core-loop/tests/b[^/]*\.gd$`, minus sketches/core-loop/tests/brindle_rim_throw_test.gd (C22's). The script runs `node scripts/strip-comments.mjs` with those paths. Write a second script that runs the same command with `--dry-run`. Never pass the tests folder, which would strip all 1617 tests. The writer rules forbid globs, `$(...)` and pipes in one command.
- **2. Run the codemod (one commit).** Run the strip script once. Expected: exit 0, 138 'total' lines (one per path) summing to 'deleted 1962' across 128 files, and no 'refused' line. No hand edit and no quirk tag. It keeps the 39 machine headers (38 `# smoke:` at line 1 or 2 and bindings_table_test.gd's `# fast-lane sources:`). It deletes the two dead `# smoke: timeout=` lines at bot_shed_chase_test.gd:14 and brindle_bowl_spill_test.gd:10 and the 5 `.md` line pointers in comments. Three code lines lose their trailing comment: boss_weak_parts_test.gd:474, bot_cadence_band_test.gd:834 and buff_ledger_test.gd:367. Commit message: the codemod and the slice, 1962 comments deleted, code tokens identical.
- **3. Proofs (pasted into the pull request).** (a) `node scripts/token-diff.mjs --base <base>` from a clean checkout at the head prints `token-diff: identical`. (b) The dry-run script prints 'would delete 0 in 0 of 1 files' on all 138 lines. (c) `git diff --shortstat <base>` prints '128 files changed, 3 insertions(+), 2077 deletions(-)'. In `git diff -U0 <base> -- sketches/core-loop/tests`, the added lines matching `^\+[^+]` are exactly the 3 code lines above, with 0 blank added lines, and every removed non-blank line is a `#` comment except those 3 lines' old forms (1959 removed comment lines, 115 removed blank lines). Put each of these greps in a script under artifacts/local/. (d) `node scripts/sketch-fast.mjs --comment-readers` prints '15 of 1617' (was 18). beacon_open_level, bubble_gives_way and buff_ledger now read 'same', and every other row is unchanged.
- **4. Pull request text.** Record these points. The same codemod as T11, T23 and T28, with no quirk tag. The three runtime-relevant comments deleted as owned elsewhere: build_stamp_test.gd:45 by src/core/build_stamp.gd:17, buff_ledger_test.gd:235 by src/game.gd:682, and boss_lead_line_test.gd:353 by src/combat/pack_pressure.gd:169. The two unowned headless and renderer notes, bake_warm_test.gd:76 and boot_card_test.gd:51, whose rules the check labels state. The two dead `# smoke: timeout=` lines past line 5, which MARKER_LINES = 5 never read and which were below the 180 s default anyway. The three comment-readers rows that become 'same' with no change to how they run, because the runner already batches on code. Where the notable facts live: RIDE_SHARE_MIN in DECISIONS.md, the SWERVE_30_MAX open call in BACKLOG MG-11, CHILD_CAP_S and the camper projection in docs/decisions.tsv, and BASE_LOGIC_SHA in STRUCTURE-SWEEP.md rule 6 and DEEP-SWEEP.md:43. The smoke-timeout practice ('1.5x a measured solo PASS, rounded up to 10 s'), which lived only in comments. The dated headers, which stay in git history.

**Left, with reasons.**
- Leave sketches/core-loop/tests/brindle_rim_throw_test.gd (34 comments) out of T29. C22 owns it; strip it in a tail slice after C22 lands.
- Leave the design-page line pointers to D13 (LEAD-357's kind): pilots/rivet.md:356 and tarn.md:382 (`bot_six_pilots_test.gd:12-13`, already stale), sable.md:374 (`:2-3`, `:12-13`), tally.md:342 (`bot_six_tally_test.gd:1-7`) and cannon.md:517 (`:1-7`). They should cite SEEDS, MIN_WINS and 'extends bot_six_pilots_test.gd' by name. Add design-v3/SKILL-BAR.md:605 ('re-pin with dated headers') to LEAD-357's dated-header clause. These are design pages outside this slice's files, and the codemod unit should not edit prose. None is in scripts/ci/dated-records.json, but LEAD-68 proposes listing cannon.md, kest.md and tally.md as dated specs, so the Gate should rule which before D13 edits them.
- Add no quirk tag. Every outside candidate is owned in src or is a rule a check label already states, and stripping all leaves the least.
- Add no page for the smoke-timeout practice in this unit. It is a habit, not a rule any tool checks. Record it in the pull request text. If the Gate wants it kept, GATE.md would be its one home, as a separate small docs change, because 4 more test files in later slices hold it.
- Do not touch scripts/sketch-fast.mjs or scripts/sketch-fast.test.mjs. T25 owns sketch-fast.mjs, and the --comment-readers CLI test already derives its expected exit from the total, so it needs no edit even when the count reaches 0. LEAD-170's sentence saying a later slice must change it to expect 0 is wrong; the Gate should correct the pool row.
- Do not move the dead `# smoke: timeout=` lines to line 1. Live, they would still clamp to the 180 s default, so they carry nothing.
- Do not run the 18 bot-shard tests (bot_six_*, bot_skill_bar, bot_run_end, bot_world_arrivals and others at 900 to 1720 s). Token identity is the proof for a comment-only change.
- Leave the 5 `.md:\d` pointers in slice comments (LEAD-358's kind) to T29. D13 must not rewrite them, because T29 deletes them.

**Done looks like.** The 128 changed slice files hold no comment except the 39 machine headers (lines 1-2). `strip-comments.mjs --dry-run` over the 138 paths prints 0 to delete and 0 refused. `token-diff` against the base prints identical. `git diff --shortstat <base>` prints 128 files, 3 insertions and 2077 deletions, and the -U0 added lines are exactly the 3 code lines that lost a trailing comment. `--comment-readers` prints 15 of 1617. The plain `npm run sketch:fast -- --base origin/entropy/gate` call, the extra --test call, `npm run sketch:lint` and the pre-push hook are green, or each red is shown red on the base too (known: bot_stub_boss and bot_park_trace_repeat flakes; bot_chain_hand and bot_completionist_repeat red on main, both bot-shard tests the plain call does not run). The draft pull request against entropy/gate carries the proofs and the recorded reasons.

**Focused tests.**
- Plain call: `npm run sketch:fast -- --base origin/entropy/gate`. The dry run predicts 121 tests (16 solo), about 1033 s at width 9 plus the import stage, with 6 deferred and 18 sent to bot shards. Use the nohup and caffeinate wait.
- One extra call: `npm run sketch:fast -- --base origin/entropy/gate --base-check --test unit_suite_test --test every_script_compiles_test --test test_tool_owners_test --test boss_lead_line_brindle_test --test boss_lead_line_brindle_ram_test --test boss_lead_line_miniboss_test --test presentation_random_lint_test --test codex_coverage_test --test enemy_catch_trap_asset_test`. It covers the whole-tree SourceScan scanners, which a tests-only change does not pick, plus the 6 tests the plain call defers past its budget (3 of them extend boss_lead_line_test.gd). Timings total about 190 s.
- `npm run sketch:lint` (expect 0 findings and the same baseline counts as the base).
- `node scripts/token-diff.mjs --base <base>` must print identical.
- The dry-run script over the 138 paths must print 0 on every total line.
- `node scripts/sketch-fast.mjs --comment-readers` must print 15 of 1617.

**Risks.**
- Writer command shape: the 138-path codemod call and the diff greps must live in scripts under artifacts/local/. Pointing the codemod at the tests folder would strip every test, and passing brindle_rim_throw_test.gd would collide with C22.
- File-level overlap with G50 (widget builders above src/core, LEAD-163/173) is possible. If G50 moves or renames src/combat/boss_model.gd or src/boss/mind_dress.gd, it edits the preload lines of boss_bughunt_test, boss_clip_isolation_test, boss_dress_test and boss_owners_test, and three of those are T29 files. The codemod is idempotent, so on a conflict take G50's side and rerun the strip script; either order works, but T29 first is simpler.
- D13 overlaps on facts, not files. If D13 rewrites the pilots pages with new line numbers instead of names, it must land after T29, because T29 moves SEEDS/MIN_WINS from lines 17-18 to 8-9. Citing names makes the order irrelevant. D13 must also not touch the 5 `.md` pointers in slice comments.
- No file overlap with T30 (r* tests), G47 (no slice file passes `self` to SourceScan), G48 (scripts only), C24 (no slice file names LEAD-167's members) or G49 (lint and baseline; the baseline is unchanged by T29). In-flight T25 owns none of the 138, and C22 owns only the excluded brindle_rim_throw_test.gd.
- The plain call is long (about 17 minutes of tests plus the import and slot wait) and includes the known flakes bot_stub_boss_test and bot_park_trace_repeat_test. Rerun a red alone and compare with the base before calling it red.
- The deleted comments carry history (107 dated lines) and one unwritten practice, the smoke-timeout rule. The pull request text is their only new record besides git history.

**Not settled.**
- Whether the Gate wants bake_warm_test.gd:76 ('The renderer only learns of a node that is in the tree when a frame is drawn') kept as a `# quirk:`. It is a real engine behaviour with no tag in src/presentation/bake_warm.gd. I recommend deleting it because the check label states the two-frame rule. Tagging it would mean cutting the line to one sentence, which adds a period. The same question applies, more weakly, to boot_card_test.gd:51 (a headless window has no vsync).
- Whether the smoke-timeout practice ('1.5x a measured solo PASS, rounded up to 10 s') should get a home in GATE.md. It lives only in test comments: 2 in this slice, 4 more in later slices.
- Whether pilots/cannon.md, kest.md and tally.md are dated specs (LEAD-68). That decides whether D13 fixes their line pointers or leaves them as history.
- G50's exact file list. I could only infer, from LEAD-163 and LEAD-173, that boss_model.gd and mind_dress.gd may move.
- I did not run Godot. Every conclusion comes from reading, the judge, the codemod's token guard, token-diff, sketch-lint, the picker's Node tests and `--comment-readers` on scratch copies of 0367db836. The selection estimate comes from the picker's dry run, not a timed run.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- The G50 overlap list is short by one file. sketches/core-loop/tests/brindle_reel_test.gd:7 also has `const BossModel := preload("res://src/combat/boss_model.gd")`. It is a T29 file, and the codemod deletes some of its comments. The scope names only boss_bughunt, boss_clip_isolation, boss_dress and boss_owners. boss_owners_test.gd also has boss_model.gd and mind_dress.gd as path strings in code (lines 32, 47, 111, 114, 119 and 120), but T29 deletes nothing in it. boss_plate_test.gd:10-11 and borderlands_look_test.gd:13 preload ui_fonts.gd and ui_tokens.gd. Those files are what G50 moves widgets toward, so they probably will not move. This changes no test result. It only adds brindle_reel_test.gd to the files where a merge conflict with G50 could happen. Note that boss_model.gd is in src/combat, not src/boss.

**Claims in the scope that are wrong.**
- Minor: the scope reads boss_model.gd as possibly in src/boss in places. LEAD-163 says `boss/boss_model.gd`, but at the tip the file is src/combat/boss_model.gd. That is the path every slice preload uses.
- Minor: the picker's time estimate depends on the machine. On this Mac, `node scripts/sketch-fast.mjs --base HEAD~1 --dry-run` printed 'selected 121 tests (16 solo), about 997s at width 13'. The scope gave about 1033 s at width 9. The test count, the 6 deferred tests and the 18 bot-shard tests are the same.

**Overlap with the unit in flight.**
- None with in-flight T25. tree_bot_test, seed_replay_test, sketch-fast.mjs and selection-mutation.test.mjs are not in the slice. Running sketch-fast.mjs --comment-readers and --dry-run only reads it.
- None with in-flight C22 once brindle_rim_throw_test.gd is left out. `git grep -l -P '\b_knocked_speed\b|_on_player_hit' 0367db836 -- sketches/core-loop/tests` gives exactly one b* file (brindle_rim_throw_test.gd). The other C22 files (flail_swing_test, enemy_swarm_remnant_asset_test and the unit cases) do not start with b.
- Candidate G50 (widget builders above src/core) may touch the preload lines of 4 slice files that T29 changes: boss_bughunt, boss_clip_isolation, boss_dress and brindle_reel. boss_owners would also be touched, but T29 does not change it. The codemod never changes a code line, and running it again is safe, so either order works. T29 first is simpler. If they conflict, keep G50's preload lines and run the strip script again.
- Candidate D13 shares facts with T29 but no files. The pilots pages cite bot_six_pilots_test.gd and bot_six_tally_test.gd by line number. If D13 cites names, the order does not matter. If it cites line numbers, it must land after T29. D13 must not edit the 5 `.md:N` pointers that sit in slice comments, because T29 deletes them.
- No file overlap with T30, G47, G48, C24 or G49. A grep of the slice for LEAD-167's members and for `SourceScan.<call>(self` printed 0 files.

**The plan the check recommends.** The scope's plan is already the smallest: one commit that runs the codemod, with no hand edits and no quirk tags. I found nothing that leaves less code. I reproduced it on a scratch copy of 0367db836 (scratchpad/t29v). There are 139 b*.gd files. Taking out brindle_rim_throw (C22's) leaves 138. A grep counts 2032 comment lines in 134 files before that exclusion. The dry run exits 0, refuses nothing, and its 138 'total' lines are nonzero for 128 files. Applying it gives `128 files changed, 3 insertions(+), 2077 deletions(-)`, and token-diff prints identical. A second dry run deletes 0 in all 138 files. The only comment lines left are the 39 machine headers (`# smoke:` and `# fast-lane sources:`), all at line 1 or 2. sketch-lint prints 'pass: 0 findings' with the same baseline counts (L15=124, L19=49, L24=4). `--comment-readers` prints 15 of 1617, and none of the differing rows is a slice file. Two checks the scope did not run also hold. (1) I ran the runner's own isBot, isSolo, testTimeoutMs, testFixedFps and batchable on the before and after text of all 138 files: 0 differ. So no test's tier, timeout, solo status or batching changes, including the two `# smoke: timeout=` lines past line 5 that get deleted. (2) SourceScan reads raw text and does not skip comments. But every test that scans the tests folder (code_citations_case, combat_helper_owners_case, mesh_fx_owners_case, world_reach_ins_case, test_tool_owners_test, every_script_compiles_test and bmb_seams_case) either expects an empty result or pins only src paths. No allowlist names a tests/b* file (`git grep -P 'tests/b[a-z0-9_]*_test\.gd'` outside the slice found none in tests, tools or src). Deleting comments can only remove matches, so none of these goes red. Keep the 138-path slice whole. One writer can finish it in one session.

**What the brief must carry.**
- Add brindle_reel_test.gd to the list of possible G50 conflicts, next to boss_bughunt, boss_clip_isolation and boss_dress. If G50 lands first, keep its preload lines and run the strip script again.
- State as a proof that the runner reads every test the same way: for each of the 138 files, isBot, isSolo, testTimeoutMs, testFixedFps and batchable from scripts/lib/godot-test-runner.mjs return the same values on the base and the head. A small node script under artifacts/local/ shows 0 differences, which proves that deleting the `# smoke: timeout=` lines at bot_shed_chase_test.gd:14 and brindle_bowl_spill_test.gd:10 changes no time limit.
- Record that SourceScan does not skip comments, and that every scanner over res://tests either expects empty or pins only src paths, so removing comments cannot turn one red. Tell the writer to grep the allowlists in test_tool_owners_test.gd and the unit cases for a tests/b* path before running sketch:fast. At the tip there are none.
- Say that sketch-lint needs the design-v3 pages (it reads design-v3/NAMES.md). Run it in the real worktree, not on a scratch copy that holds only scripts and tests.
- Keep the scope's recorded points: leave out brindle_rim_throw_test.gd (C22), make no edit to sketch-fast.mjs or sketch-fast.test.mjs (T25), and add no quirk tag. Put the smoke-timeout practice ('1.5x a measured solo PASS, rounded up to 10 s') in the pull request text. It lives only in comments, at bot_skill_bar_test.gd:2-3 and bot_chain_hand_test.gd in this slice, and in park_crib_foot, posture_bands_swarm, stage_entry_budget and weapon_cadence later. Leave the pilots-page line pointers (rivet.md:356, tarn.md:382, tally.md:342, sable.md:374, cannon.md:517) and SKILL-BAR.md:605 to D13.
