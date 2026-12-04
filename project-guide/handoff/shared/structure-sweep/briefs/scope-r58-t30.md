# Scope of unit T30, round 58

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T30: strip explanatory comments from the top-level Godot tests whose names start with "r" (the next tests slice of LEAD-170)

**Why.** At tip 0367db836 the 74 top-level sketches/core-loop/tests/r*.gd files hold 1205 lines that start with `#`, in 72 of the files. The judge sorts them into 1198 'other', 9 'machine' and 0 'quirk'; 2 of the 'other' are trailing comments. The existing codemod scripts/strip-comments.mjs refuses 0 files and would delete 1198 comments in 72 files. It is idempotent: a second dry run finds 0. The plan follows T28's method with one fix T28 did not need: scripts/godot-home.test.mjs lists run_tier_test.gd as a file allowed to spell a Godot binary path, and the only spelling is the comment at run_tier_test.gd:33. Stripping without deleting that entry fails `only the owner and the files listed with a reason spell a Godot binary path`. I reproduced the failure on a scratch git copy, and deleting the entry fixes it (17/17 pass). No in-flight unit owns any slice file. The plan removes about 1268 lines and adds 4. One writer can do it in one session: one small hand commit, one codemod run plus a one-line allowlist delete, then the proofs.

**Files it would change.**
- sketches/core-loop/tests/radio_dial_blurb_test.gd
- sketches/core-loop/tests/radio_page_test.gd
- sketches/core-loop/tests/radio_test.gd
- sketches/core-loop/tests/ram_warning_test.gd
- sketches/core-loop/tests/rarity_ladder_test.gd
- sketches/core-loop/tests/reach_gates_test.gd
- sketches/core-loop/tests/reach_map_test.gd
- sketches/core-loop/tests/reach_secret_test.gd
- sketches/core-loop/tests/recipe_props_test.gd
- sketches/core-loop/tests/redline_test.gd
- sketches/core-loop/tests/reduce_flashes_test.gd
- sketches/core-loop/tests/reduced_motion_test.gd
- sketches/core-loop/tests/regen_rolling_test.gd
- sketches/core-loop/tests/relay_charge_test.gd
- sketches/core-loop/tests/relay_models_test.gd
- sketches/core-loop/tests/relay_park_test.gd
- sketches/core-loop/tests/relay_stack_test.gd
- sketches/core-loop/tests/release_gate_placeholder_test.gd
- sketches/core-loop/tests/relics_data_test.gd
- sketches/core-loop/tests/relics_per_world_test.gd
- sketches/core-loop/tests/relics_run_test.gd
- sketches/core-loop/tests/rescue_cage_asset_test.gd
- sketches/core-loop/tests/rescue_prompt_test.gd
- sketches/core-loop/tests/rescue_quest_test.gd
- sketches/core-loop/tests/rescue_state_read_test.gd
- sketches/core-loop/tests/rest_bake_threaded_test.gd
- sketches/core-loop/tests/restart_latency_test.gd
- sketches/core-loop/tests/restart_parity_worlds_test.gd
- sketches/core-loop/tests/reticle_cadence_test.gd
- sketches/core-loop/tests/reticle_over_pilot_test.gd
- sketches/core-loop/tests/retired_retry_text_test.gd
- sketches/core-loop/tests/reward_gate_crossing_test.gd
- sketches/core-loop/tests/reward_gate_nameplate_test.gd
- sketches/core-loop/tests/reward_gates_park_test.gd
- sketches/core-loop/tests/reward_gates_slot_row_test.gd
- sketches/core-loop/tests/reward_once_routes_test.gd
- sketches/core-loop/tests/rib_cache_height_test.gd
- sketches/core-loop/tests/rib_cache_spots_test.gd
- sketches/core-loop/tests/ride_aim_test.gd
- sketches/core-loop/tests/rig_loop_seam_test.gd
- sketches/core-loop/tests/ring_out_test.gd
- sketches/core-loop/tests/rivet_full_cut_late_test.gd
- sketches/core-loop/tests/rivet_kit_test.gd
- sketches/core-loop/tests/rivet_revolvers_test.gd
- sketches/core-loop/tests/rivet_set_piece_test.gd
- sketches/core-loop/tests/rivet_warm_hitch_test.gd
- sketches/core-loop/tests/rogue_director_test.gd
- sketches/core-loop/tests/rogue_phase_test.gd
- sketches/core-loop/tests/roster_chassis_test.gd
- sketches/core-loop/tests/roster_speed_ratio_test.gd
- sketches/core-loop/tests/roster_test.gd
- sketches/core-loop/tests/route_proof_test.gd
- sketches/core-loop/tests/run_entrance_doc_test.gd
- sketches/core-loop/tests/run_identity_session_test.gd
- sketches/core-loop/tests/run_log_abandon_test.gd
- sketches/core-loop/tests/run_log_boss_attacks_test.gd
- sketches/core-loop/tests/run_log_pack_kinds_test.gd
- sketches/core-loop/tests/run_log_posture_stages_test.gd
- sketches/core-loop/tests/run_log_sitting_test.gd
- sketches/core-loop/tests/run_moments_test.gd
- sketches/core-loop/tests/run_opening_test.gd
- sketches/core-loop/tests/run_prev_backup_test.gd
- sketches/core-loop/tests/run_resume_boss_won_test.gd
- sketches/core-loop/tests/run_resume_cleared_test.gd
- sketches/core-loop/tests/run_resume_test.gd
- sketches/core-loop/tests/run_resume_worlds_test.gd
- sketches/core-loop/tests/run_save_interrupt_test.gd
- sketches/core-loop/tests/run_state_wear_whole_test.gd
- sketches/core-loop/tests/run_store_refusal_test.gd
- sketches/core-loop/tests/run_store_test.gd
- sketches/core-loop/tests/run_tier_dials_test.gd
- sketches/core-loop/tests/run_tier_test.gd
- scripts/godot-home.test.mjs

**Searches it ran.**
- Slice list: `git ls-tree --name-only 0367db836 -- sketches/core-loop/tests/ | grep -P '^sketches/core-loop/tests/r[^/]*\.gd$'` printed 74 .gd files. The .gd.uid files are not touched.
- In-flight exclusions: `git grep -l -P '\b_knocked_speed\b|_on_player_hit' 0367db836 -- sketches/core-loop/tests`, filtered to tests/r*.gd, printed 0. No T25 or C22 named file starts with r, so no slice file is excluded.
- `git grep -c -P '^\s*#' 0367db836 -- 'sketches/core-loop/tests/r*.gd'` printed 72 files and 1205 lines. With `'^#'` (column 0 only) it printed 72 files and 924 lines. risk_reward_distribution_test.gd and run_save_bytes_test.gd hold no comment.
- Codemod dry run on a scratch archive: `node scripts/strip-comments.mjs --dry-run <74 paths>` exited 0 with 0 refused. The 74 'total' lines sum to 'would delete 1198' in 72 files.
- Judge (readComments from scripts/lib/comment-lines.mjs) over the 74 files: other 1198, machine 9, quirk 0. 1205 lines are whole-line and 2 comments are trailing: rivet_full_cut_late_test.gd:69 and run_store_test.gd:161. 1198 + 9 - 2 = 1205 matches the grep, so no `#` line sits inside a string.
- The 9 kept machine lines: `# smoke:` at regen_rolling:1, relay_park:1, restart_latency:1, run_resume_boss_won:2, run_save_interrupt:2, run_tier_dials:2 and run_tier:2; `# fast-lane sources:` at reduce_flashes:2 and reduced_motion:2. run_tier_dials_test.gd:3 continues its smoke header's parenthesis ('# default 180 s cap killed it in the chunk)'), and the judge classes it 'other'. The codemod alone would leave line 2 ending '...on w30's, where the'.
- Smoke-header readers: godot-test-runner.mjs reads only the SOLO, BOT, FIXED_FPS and TIMEOUT markers. token-diff.mjs lexGd turns a `# smoke:` line in the first 5 lines into a PRAGMA token with its whole text, so trimming a header's parenthesis shows as one PRAGMA change.
- `node scripts/strip-comments.mjs --candidates <74 paths>` printed 21 lines naming outside words. A wider grep (Jolt|glTF|import|MultiMesh|RID|thread|freed|segfault|lags|identity|deferred ...) printed about 60 more. Reading each in context, one is a true engine quirk with no other home: restart_parity_worlds_test.gd:105-106 (a sync_to_physics body's node transform lags until the next physics step, which is why `_lane(b)` at :117 computes the barge from its spec).
- Quirk notes that already have an owner: rescue_state_read_test.gd:29-30 (Light3D freed on stage change crashes 4.7.2) is owned by `# quirk:` at src/presentation/world_look.gd:541 and lint L6. rivet_revolvers_test.gd:45 (node names lose dots on import) is owned by `# quirk:` at tests/support/pilot_clip_trigger.gd:104. run_tier_test.gd:151-153 (Apple sinf/cosf) is owned by project-guide/handoff/DEVICES.md:27 'Pins', which says the cause is unproven.
- `git grep -l -E 'Godot_v?([0-9]+\.[0-9]|\$?\{|\$[A-Za-z_])|org\.godotengine\.Godot' 0367db836 -- . ':!*.md'` printed 13 files. The only slice file is run_tier_test.gd, at its comment line 33 only. scripts/godot-home.test.mjs:93 lists it in SPELLS_GODOT_PATH, and the test deepEquals the list against the grep. On a scratch git repo the stripped tree fails that test (actual lacks run_tier_test.gd); after deleting line 93 it prints pass 17, fail 0.
- Line citations into slice files: `git grep -n -P '\br[a-z0-9_]*_test\.gd(:|#L| line )\d+' 0367db836` printed docs/decisions.tsv:939 (run_tier_test.gd:192, a dated log), two frozen structure-sweep survey pages, design-v3/COSMETICS-ART-BRIEFS.md:203 and tools/blender/outfits/README.md:49. The last two cite `tests/rivet_set_piece_test.gd:849-850`, and at the tip those lines are `_t.check("three rows register...` and a blank line; the pending-art checks sit at :1201-1206. Both citations are already stale and point at code, not a comment.
- `git grep -n -P '\.md:\d' 0367db836 -- 'sketches/core-loop/tests/r*.gd'` printed 2 hits, both comments that go: relay_charge_test.gd:8 and restart_latency_test.gd:4 (BIBLE.md:582, already stale). D12's L25 baseline has no r* entry.
- Readers by test name: `git grep -n -P '\b(<74 names>)\b'` over scripts, tests, tools, src and data printed only name or path uses. These include sketch-fast.timings.json, gate/bands.json, gate/shard.mjs, sketch-export(.test).mjs (release_gate_placeholder output lines), selection-mutation.test.mjs:198 (retired_retry_text pick), sketch-lint.baseline.json (restart_latency, reach_secret, regen_rolling, rivet_kit, rescue_cage_asset; code counts), test_tool_owners_test.gd:17-18 (run_tier_test.gd function names), and preloads or extends of rivet_kit, rivet_set_piece and rivet_revolvers. None reads a comment.
- Self-reads: `git grep -n -P 'source_code|get_script\(\)|FileAccess...res://tests'` over the slice printed 5 hits. None reads its own text: run_log_posture_stages_test.gd:21 writes a stub's source_code.
- Whole-tree SourceScan scanners with res://tests in their roots: every_script_compiles_test, test_tool_owners_test, unit/bmb_seams_case, unit/code_citations_case, unit/combat_helper_owners_case, unit/mesh_fx_owners_case and unit/world_reach_ins_case. None keys an r* file. bmb_seams skips comment lines. CONTACT_KINDS, charging, InputEventKey.new() and screens._press appear in no slice comment, apart from relay_stack 'charging', which is not a `._charging` reach. Deleting comments can only remove matches.
- `node scripts/sketch-fast.mjs --comment-readers` on the scratch tree reads '18 of 1617' on base and '17 of 1617' after the strip. The only change is rivet_kit_test.gd ('batch false/true'): a 'warm' in its comment at :224. The runner's batchable() already reads code only and says true, so no runner decision changes. All 74 slice rows print 'same'. sketch-fast.test.mjs only asserts that the exit status matches the count.
- Scratch git repo, plan applied: sketch-lint prints the same '0 findings' line and the same baseline counts on base and head. A second dry run prints 0. token-diff from the tag commit (working vs HEAD) prints 'identical'. token-diff --base <base> prints exactly 2 differences: the run_tier_dials PRAGMA trim and the godot-home STRING entry. `git diff -U0` adds exactly 4 non-blank lines and removes exactly 3 non-`#` lines. numstat: 73 files, +4 -1268. selection-mutation 17/17, sketch-fast.test 96/96, strip-comments.test 19/19, sketch-lint.test 114/114. The full node suite fails 8, the same 8 as on base: pre-push.test x5, orchard-renderer, and tooling x2 for missing playwright.
- Overlap greps: `git grep -l -P 'set_cooldown_s|cross_synergy_count|_cross_counts|note_micro|_micro_counts|_trigger_tether_slam' -- tests` printed 10 files, none starting with r (C24 is clear). `git grep -n -P 'drop_attack|cancel_attack|_on_slammed|_parts\b'` over the slice printed restart_parity_worlds_test.gd:144 `w._on_slammed` (the world, not a C22 file) and unrelated `_longest_parts`. The only slice file that uses SourceScan is retired_retry_text_test.gd (:3, :94, :97, :111, :118, :129), which bears on G47.

**Parts.**
- **1. Hand commit: one quirk tag and one header trim.** Deletions only, no new words. (a) sketches/core-loop/tests/restart_parity_worlds_test.gd line 105: replace `# Where the lane puts the barge at its time: a sync_to_physics` with `# quirk: a sync_to_physics`, so the line reads `\t\t\t# quirk: a sync_to_physics body shows a move only`. Line 106 stays as it is, and the judge keeps it as the continuation of a single sentence (checked on scratch: both lines classed 'quirk'). (b) sketches/core-loop/tests/run_tier_dials_test.gd: line 2 becomes `# smoke: timeout=300s` (drop the unfinished parenthesis), and line 3 is deleted. timeout=300s is the only part a tool reads. Without this, the codemod leaves a header that ends '...where the'. Commit message: what was tagged or trimmed and why.
- **2. Codemod commit: strip the slice and drop the stale allowlist entry.** From the repo root, run `node scripts/strip-comments.mjs` with the 74 explicit sketches/core-loop/tests/r*.gd paths, never the folder, which would strip about 1617 tests. Because of the command-shape rules, generate the list into a script under artifacts/local/. Expected: one 'total' line per path that sums to 'deleted 1195' (1198 - 2 tagged - 1 hand-deleted), 72 files touched, 0 refused. risk_reward_distribution_test.gd and run_save_bytes_test.gd show 0. Before staging, run `node scripts/token-diff.mjs --base HEAD`, which must print `token-diff: identical (HEAD vs working)`. Then, in the same commit, delete line 93 of scripts/godot-home.test.mjs: `"sketches/core-loop/tests/run_tier_test.gd": "a dated re-pin note records the command it ran",`. The note it names is run_tier_test.gd:33-35, which this commit deletes, and the SPELLS_GODOT_PATH deepEqual test fails without the delete.
- **3. Proofs (paste into the PR).** (a) Second `strip-comments.mjs --dry-run <74 paths>`: every total line reads 'would delete 0'. (b) `node scripts/token-diff.mjs --base <base>` prints exactly 2 differences: `run_tier_dials_test.gd:2 PRAGMA("smoke:timeout=300s (92-129 s ...where the") -> PRAGMA("smoke:timeout=300s")` and the godot-home.test.mjs:93 STRING entry; token-diff for commit 2 alone was identical (part 2). (c) `git diff -U0 <base> -- sketches/core-loop/tests scripts`: exactly 4 added non-blank lines (the `# quirk:` line, `_kit._last_aim = Vector3.RIGHT` and `DirAccess.make_dir_recursive_absolute(tmp)` without their trailing comments, and `# smoke: timeout=300s`) and exactly 3 removed lines that do not start with `#` (the 2 trailing-comment originals and the godot-home entry); numstat 73 files, +4 -1268. (d) `node scripts/sketch-fast.mjs --comment-readers` drops by exactly 1 from base (18 to 17 at this tip): rivet_kit_test.gd leaves the DIFFERS list, and every tests/r*.gd row reads 'same'. (e) `node --test scripts/godot-home.test.mjs` passes 17/17.
- **4. Pull request text.** Record the facts whose only home was a deleted comment, and where each lives now. relics_per_world_test.gd:110-112: a deferred lambda on a freed instance logs an engine ERROR, so interact.gd defers a bound method, which the checks 'the deferred placement is a bound method' and 'a stale stage places nothing' pin. rescue_state_read_test.gd:29-30: owned by world_look.gd:541 `# quirk:` and lint L6. rivet_revolvers_test.gd:45: owned by tests/support/pilot_clip_trigger.gd:104 `# quirk:`. run_tier_test.gd: the Mac sinf/cosf cause is in DEVICES.md 'Pins', the Linux BASE_SCHEDULE re-read is BACKLOG W1-147, the re-pin method is the test's own `--record-base` argument (run_tier_test.gd:232-258), PRESENTATION_FIELDS is ruling RT1 in docs/decisions.tsv RUN-TIER-PIN, and the dated re-pin history stays in git. run_tier_dials's dropped timing evidence (92-129 s in a gate chunk, 158 s alone on w30) stays in git. run_opening_test.gd:43-44 (one physics tick a frame so a loaded box does not pack ticks) is the same note hit_stop_ticks_test, ui_skill_bar_test and juice_budget_test carry, and their slices should treat it the same way. Name the codemod as the one T11, T23 and T28 ran.

**Left, with reasons.**
- Leave project-guide/handoff/DEVICES.md:27 ('the test comments name the platform's sinf and cosf rounding'). After T30 it is still true, because posture_bands_flume_test.gd:124 and posture_bands_reactor_test.gd:80 (p slice) keep the note. LEAD-170 already says the slice that strips the last of them rewords it.
- Leave the other four `# smoke:` headers with explanatory parentheses (regen_rolling:1, relay_park:1, restart_latency:1, run_resume_boss_won:2). Their sentences are whole, and T28 kept the same kind; trimming them would put 4 more PRAGMA changes into token-diff for no reader gain. Trim only run_tier_dials, whose sentence the codemod would cut in half.
- Leave design-v3/COSMETICS-ART-BRIEFS.md:203 and tools/blender/outfits/README.md:49 (`tests/rivet_set_piece_test.gd:849-850`). They point at code, not a comment, and were already stale (the pending checks are at :1201-1206). Report them as a new lead, or fold them into D13 or LEAD-357, so they cite the check label (e.g. 'Calibrated is live') rather than a line.
- Leave design-v3/pilots/sable.md:370 ('Re-pins with dated headers ... relics_data_test and relics_per_world_test') and tally.md:383. They belong to the project-wide 'dated header' convention T28 already reported, for LEAD-170's last slice and the no-list lint rule.
- Leave docs/decisions.tsv:939 (run_tier_test.gd:192) as a dated log row.
- Leave the LEAD-170 pool row's 'Five top-level test comments still point to tests/support/platform_pin.gd (run_tier_test, ...)'. The Gate updates the records; the writer does not edit pool.tsv.
- Do not tag relics_per_world_test.gd:110-112 or run_opening_test.gd:43-44. Each explains a code choice that a check or a named setting already carries. The PR text keeps the reason.
- Do not move the relics_per_world engine note into src/world/interact.gd:47 as a new quirk. That adds a comment to src for a behaviour the test already pins.
- Do not run the three bot-marked tests alone (run_tier 154 s, run_save_interrupt 140 s, restart_latency 120 s in the timings). The plain call sends them to bot shards, and token identity is the proof.

**Done looks like.** The 72 slice files hold no comment except the 9 machine headers (7 `# smoke:`, with run_tier_dials_test.gd:2 reading exactly `# smoke: timeout=300s`, and 2 `# fast-lane sources:`) and the 2-line `# quirk:` note at restart_parity_worlds_test.gd. A second `strip-comments.mjs --dry-run` over the 74 paths reports 0 to delete and 0 refused. scripts/godot-home.test.mjs no longer lists run_tier_test.gd and passes. token-diff against the base shows only the run_tier_dials PRAGMA trim and the godot-home entry. `--comment-readers` is down by exactly 1 (rivet_kit_test), with every r* row 'same'. Green: the plain `npm run sketch:fast -- --base origin/entropy/gate`, the extra `--test` call, `npm run sketch:lint`, `npm test`, `node scripts/ci/format-changed.mjs --base origin/entropy/gate` and `npm run lint:js`; any red is shown red on base too (known: run_opening_test flake, reach_secret_test LEAD-126). A draft PR against entropy/gate carries the proofs and the recorded facts.

**Focused tests.**
- npm run sketch:fast -- --base origin/entropy/gate (picks the 72 changed tests, the tests that extend or preload them: ball_inside_body_test, rivet_full_cut_late_test, rivet_warm_hitch_test, kest_clacker_test, world_one_shell_kest_test and world_one_shell_rivet_test, and the node test godot-home.test.mjs; bot tests go to shards)
- npm run sketch:fast -- --base origin/entropy/gate --base-check --test unit_suite_test --test every_script_compiles_test --test test_tool_owners_test (whole-tree SourceScan readers of res://tests, not picked for a tests-only change)
- node --test scripts/godot-home.test.mjs
- npm run sketch:lint
- npm test; node scripts/ci/format-changed.mjs --base origin/entropy/gate; npm run lint:js (a scripts/*.mjs file changed)
- node scripts/token-diff.mjs --base <base> (exactly the 2 expected differences) and, before the godot-home edit, node scripts/token-diff.mjs --base HEAD (identical)
- node scripts/strip-comments.mjs --dry-run <74 paths> (0 everywhere)
- node scripts/sketch-fast.mjs --comment-readers (count down by exactly 1, every tests/r*.gd row 'same')

**Risks.**
- Missing the godot-home allowlist delete turns `npm test` red: 'only the owner and the files listed with a reason spell a Godot binary path' fails, as reproduced on scratch. The strip and the delete must go in the same commit.
- token-diff against the base is not 'identical' by design: it shows the run_tier_dials PRAGMA trim and the godot-home STRING. The writer and the reviewer must expect exactly those 2 lines. Running token-diff after the codemod and before the godot-home edit gives the clean 'identical' proof for the strip itself.
- Possible file overlap with G47 (SourceScan's reporter is checked). The only slice file that calls SourceScan is retired_retry_text_test.gd (:94, :97, :111, :118, :129, with `_t` as reporter). If G47 changes callers, that file conflicts. Land G47 first, or on conflict take G47's side and rerun the idempotent codemod over the 74 paths.
- No file overlap with T29 (b slice): no b* test spells a Godot path, so T29 does not touch godot-home.test.mjs. Both lower the `--comment-readers` count (T29 clears beacon_open_level, bubble_gives_way and buff_ledger), so each proof should say 'down by N from base', not a fixed number. Either order works.
- No file overlap with D13 (pages only), C24 (its test callers are b/c/s/t/w files), G48 (scripts tests), G49 (sketch-lint rule; lint output is unchanged by this slice) or G50 (src/ui; retired_retry_text_test scans UI text, so a G50 edit there would be a second, unlikely overlap). If D13 rewrites the rivet_set_piece_test.gd:849-850 citations with line numbers, land T30 first, because T30 shifts that file by about 100 lines. Citing by check label avoids any order.
- No overlap with in-flight T25: none of its four files is touched, and selection-mutation.test.mjs passes 17/17 on the stripped tree, with retired_retry_text_test reading 'same'. No overlap with in-flight C22: no slice test calls `_knocked_speed` or `_on_player_hit`; restart_parity_worlds_test.gd:144 calls the world's `_on_slammed`, which is not a C22 file.
- The plain sketch:fast call runs about 70 non-bot tests, including solo regen_rolling (13 s) and relay_park (38 s), and the shards run run_tier, run_save_interrupt and restart_latency. Expect 20 minutes or more; use the nohup plus caffeinate wait. run_opening_test is a known flake under load, so rerun it alone before calling it red.
- Command shape: the 74-path codemod call, the dry run and the diff checks must be script files under artifacts/local/, because the rules forbid globs, $(...) and pipes in one command. Passing the folder would strip every test.

**Not settled.**
- Whether the Gate wants the restart_parity_worlds_test.gd quirk tag or a strict strip-all. The note is a true engine behaviour (AnimatableBody3D sync_to_physics applies moves in the next physics step) that explains why `_lane(b)` computes from the spec rather than the node, and no src quirk owns it. Strip-all leaves 2 fewer lines.
- Whether the Gate prefers trimming run_tier_dials_test.gd's smoke header (my recommendation: one PRAGMA change in token-diff) or leaving the cut-off parenthesis '...where the', which keeps token-diff identical across the board.
- A records conflict that T30 exposes but should not settle. run_tier_test.gd's last notes (:159-163, :189) say the Linux BASE_SCHEDULE and BASE_RUN stay untouched for W1-147 / W46-S1, while project-guide/handoff/STATE.md:22 says run_tier_test was re-pinned on Linux 'ahana' (BASE_SCHEDULE, BASE_RUN), and BACKLOG.md:6706 (W1-147) still lists the Linux BASE_SCHEDULE re-read as owed. After T30 only STATE.md and BACKLOG speak, and the Gate should reconcile them.
- G47's exact file list (whether it edits retired_retry_text_test.gd). I could not see G47's scope.
- I did not run Godot. Every conclusion comes from reading, the judge, the codemod's token guard, token-diff, --comment-readers, sketch-lint and the Node tests on a scratch git copy of 0367db836 under /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/t30/repo.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- sketches/core-loop/tests/rib_cache_height_test.gd:14 holds `# smoke: solo timeout=240s` at line 14. scripts/lib/godot-test-runner.mjs reads markers only in the first MARKER_LINES = 5 lines, so the runner has never read it. The judge classes it 'other' and the codemod deletes it. Nothing changes: sketch-fast.timings.json gives the test 10500 ms, it already runs as a normal non-solo test with the default limit, and scripts/strip-comments.test.mjs:302 pins exactly this case ('a # smoke: marker below line five ... goes and wakes nothing'). token-diff's lexGd makes PRAGMA tokens only from the first 5 lines, so the deletion also leaves token-diff identical. The scope's searches list the 9 kept machine lines but never name this line among the deletions. It should be named so the reviewer does not read it as a dropped tool header.
- sketches/core-loop/tests/test_tool_owners_test.gd `_key_push_blocks` reads raw lines, comments included (`line.contains("InputEventKey.new()")`, `push_input`, and the `for ... in [true,false]` loop test), and checks ALLOWED_SINGLE_EDGE_KEY_PUSHES for stale entries, which include `res://tests/run_tier_test.gd:_card` and `:_continue_replay`. I checked it, and it is not broken: `git grep -n -P '^\s*#.*(push_input|InputEventKey|for\s+\w+\s+in\s+\[)' -- 'sketches/core-loop/tests/r*.gd'` printed 0, and run_tier_test.gd is the only slice file that calls InputEventKey.new(). The scope folds this into one clause ('InputEventKey.new() ... appear in no slice comment'). The brief should name it because it is a stale-entry allowlist keyed on a slice file, like the godot-home one. The scope's focused `--test test_tool_owners_test` already covers it.

**Claims in the scope that are wrong.**
- (none)

**Overlap with the unit in flight.**
- None at the file level with T25 or C22. `git grep -l -P '\b_knocked_speed\b|_on_player_hit' -- sketches/core-loop/tests` printed no tests/r*.gd file. `git grep -l -P 'drop_attack|cancel_attack|PRIVATE_PROBES_LEFT' -- 'sketches/core-loop/tests/r*.gd'` printed 0. No T25 file is touched.
- G47 (LEAD-355: SourceScan's untyped reporter) is probably no real overlap. retired_retry_text_test.gd passes `_t`, a T instance with `check`, at :94/:97/:111/:118/:129. Typing the parameter in tests/support/source_scan.gd needs no edit there, and neither does a scan for `SourceScan.<call>(self`. The order does not matter. On a conflict, take G47's side and rerun the idempotent codemod over the 74 paths.
- T29 (b slice) does not touch scripts/godot-home.test.mjs. run_tier_test.gd is the only tests file in SPELLS_GODOT_PATH. Both slices lower `--comment-readers`, so each proof must say 'down by N from base'.

**The plan the check recommends.** The scope's plan holds and is close to minimal. I re-ran it on a fresh scratch copy of 0367db836 (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/t30v):
- 74 r*.gd files; `git grep -c -P '^\s*#'` gives 72 files and 1205 lines.
- `strip-comments.mjs --dry-run`: exit 0, 0 refused, would delete 1198 in 72 files. A second dry run after the strip deletes 0.
- Judge: other 1198, machine 9, quirk 0, 1205 whole-line, 2 trailing.
- After the strip, no r*.gd spells a Godot path. The only spelling was run_tier_test.gd:33, so the godot-home.test.mjs:93 entry must go in the same commit.
- `--comment-readers`: 18 of 1617 before, 17 after. Only rivet_kit_test.gd leaves the list, and its row reads 'batch false/true': column 1 is batchableText (comments included), column 2 is the batchable() the runner uses at sketch-fast.mjs:2174, so the runner's decision does not change.
- sketch-lint --sketch core-loop: 0 findings and identical baseline counts on base and stripped trees.
- Tagging restart_parity_worlds_test.gd:105 with `# quirk:` makes the judge class both 105 and 106 as quirk.
- run_tier_dials_test.gd keeps line 2 cut off at '...where the' unless the writer trims it by hand.

The only smaller plan is a strict strip-all with no hand commit: no quirk tag and no header trim. It leaves 2 fewer comment lines but keeps a broken half-sentence in a tool header. I agree with the scope's choice: trim the header, and leave the quirk tag for the Gate to decide. Do not 'fix' rib_cache_height_test.gd by moving its dead `solo timeout=240s` into the header. That would change how the runner schedules and times the test (rule 1). Let the codemod delete it.

**What the brief must carry.**
- Name sketches/core-loop/tests/rib_cache_height_test.gd:14 `# smoke: solo timeout=240s` as a deletion. It sits below line 5, so godot-test-runner.mjs (MARKER_LINES = 5) never read it, strip-comments.test.mjs:302 pins that it goes, and token-diff stays identical. Do not move it into the header, because that would make the test solo with a 240 s limit, which is a change to the runner's behaviour. Say so in the PR text.
- List test_tool_owners_test.gd's stale-entry allowlist ALLOWED_SINGLE_EDGE_KEY_PUSHES (`run_tier_test.gd:_card`, `:_continue_replay`) as the second allowlist keyed on a slice file. It reads raw lines, comments included, so name the grep that clears it: `git grep -n -P '^\s*#.*(push_input|InputEventKey|for\s+\w+\s+in\s+\[)' -- 'sketches/core-loop/tests/r*.gd'` prints 0. Keep `--test test_tool_owners_test` in the extra sketch:fast call.
- State the expected deletion count after the hand commit: 1195 deleted in 72 files, 0 refused. That is 1198 minus 2 for the tagged quirk lines minus 1 for run_tier_dials line 3. Then give the final numstat: 73 files, +4 -1268.
- Note for the reviewer that the `--comment-readers` row for rivet_kit_test reads 'batch false/true'. Column 1 is batchableText (comments included) and column 2 is the live batchable() that the runner uses, so true already holds and no batching decision changes.
- Keep the scope's rule that the godot-home.test.mjs:93 delete goes in the same commit as the codemod run, with `token-diff --base HEAD` run before that edit (identical). Checked: after the strip, `grep -E` for GODOT_PATH_SPELLING over tests/r*.gd prints 0 lines.
