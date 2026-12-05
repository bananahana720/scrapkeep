# Scope of unit F6, round 69

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** F6: Every formal model except the sound arbiter is run on the Mac and its coverage page's sync line is current. First slice proposed here: the six rows whose covered files no round-69 unit touches. They are run-always-ends, rewards-banked-once, earned-save-safe, hazards-hit-everyone, flood-never-held and destructibles-safe.

**Why.** Every receipt fails today, and drift is the only reason. I ran each row at tip b483ae7ed on the Mac Studio, in a scratch shared clone at /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/f6/repo, using `node scripts/gate/model-receipts.mjs --out <scratch> --row <row> --jar /Users/hanabanana/.local/share/tlc/tla2tools-1.7.4.jar` with /opt/homebrew/opt/openjdk/bin (OpenJDK 27.0.1) first on PATH. All ten rows (sound excluded) are clean, every state count equals its pin, and every plant is caught. The failures:
- run-always-ends: today-store clean in 1,472 states, 2/2 plants. Changed since sync bc04ecbb8: build.gd, flow.gd, run_state.gd, game.gd, launch_take.gd, pause_menu.gd, screens.gd.
- rewards-banked-once: clean in 98,319, 8,009,266 and 19,042,013 states, 5/5 plants. Changed since bc04ecbb8: flow.gd, profile.gd, progress.gd, run_state.gd, game.gd.
- hazards-hit-everyone: clean in 45,981 states, 6/6 plants. Changed since bc04ecbb8: hazard_hits.gd, natural.gd, storm_seek.gd.
- flood-never-held: clean in 31,616, 1,792 and 63,392 states, 9/9 plants. Changed since 465769205: event_director.gd.
- destructibles-safe: clean in 83,322 states, 9/9 plants. Changed since bc04ecbb8: all 12 covered files (build.gd, scrap_field.gd, consumable_runtime.gd, context.gd, flow.gd, run_state.gd, game.gd, augments.gd, player_ball.gd, contraptions.gd, destructibles.gd, world.gd).
- yard-lock-safe: clean in 146,341 and 133,885 states, 11/11 plants. Changed since bc04ecbb8: 11 of 12 files (parts.gd, combat.gd, weapons.gd, beacon.gd, flow.gd, game.gd, player_ball.gd, rigid_ball.gd, overtime.gd, stage_locks.gd, world.gd).
- earned-save-safe: clean in 3,014, 3,361, 6,407 and 11,102 states, 7/7 plants. Changed since bc04ecbb8: boot.gd, flow.gd, run_state.gd, game.gd, pause_menu.gd.
- deferred-effects-safe: clean in 9,955,877 states, 24/24 plants. Changed since ed9db9fcf: bolts.gd, cannon_kit.gd, combat.gd, effects.gd, grapple_mutations.gd, flow.gd.
- brindle-presses: clean in 635 states, 5/5 plants. Changed since abd1e4b09: boss.gd, boss_rules.gd.
- weapon-cadence-safe: clean in 12,415 states, 16/16 plants. Changed since ed9db9fcf: cannon_kit.gd, combat.gd, tally_kit.gd, weapon_driver.gd, flow.gd.

Cost of a run on the Mac, at 4 workers:
- The two large rows: rewards 173 s and deferred 246 s. They ran at the same time.
- The other eight rows took 2 to 32 s each, 93 s in all.
- The full ten-row set is about 8.5 min in series, or about 4.5 min with deferred in a second lane.
- The six slice rows take about 4 min.

All 137 non-merge commits since bc04ecbb8 that touch the 28 covered files are structure-sweep units, dated 27 Nov to 4 Dec. Every one I sampled is a rename, a move, a change from a private to a public call, a constant moved to Groups, PhysicsLayers or PaletteMaterials, or a read-only query. I found no change to modelled state, so no model or config change is expected.

Why the full ten rows do not fit one unit this round:
- Size: the ten rows together have about 850 changed lines inside the functions the pages cite, plus a moved-aware read of about 4,000 changed lines of covered code. Most of that sits in the combat.gd split, which feeds the deferred, weapon and yard rows.
- C35 changes covered files: its round-68 scope adds `reset_for_tests` to src/boss/boss.gd and src/combat/combat.gd. That would reopen drift on brindle, yard, deferred and weapon right after a sync.

Slice 1 takes the six rows no round-69 unit touches. W13, D22, G70, G71, T57 and C35 change none of their covered files; among the in-flight units only C34 touches a covered file, and that is the sound row's audio.gd. Each of the six ends PASS and stays PASS through round 69. Slice 1 closes LEAD-113: storm_seek.gd falls in the hazard row; game.gd and screens.gd in run-flow; context.gd in destructibles. It also closes the consumable_runtime.gd part of LEAD-169.

**Files it would change.**
- .agents/skills/scrapkeep-verify-formal/references/coverage.md
- .agents/skills/scrapkeep-verify-formal/references/rewards-coverage.md
- .agents/skills/scrapkeep-verify-formal/references/earnedsave-coverage.md
- .agents/skills/scrapkeep-verify-formal/references/hazard-coverage.md
- .agents/skills/scrapkeep-verify-formal/references/flood-coverage.md
- .agents/skills/scrapkeep-verify-formal/references/destructibles-coverage.md

**Searches it ran.**
- Covered files and drift per row: a scratch node script imported ROWS, syncCommit and coveredFiles from scripts/gate/model-receipts.mjs and ran `git diff --name-only <sync> -- <covered>`. It printed 49 covered files in all. Changed per row: run 7/7, rewards 5/7, hazards 3/4, flood 1/1, destructibles 12/12, yard 11/12, earned-save 5/7, deferred 6/8, brindle 2/2, sound 2/5, weapon 5/5.
- Changed lines that are not moves, using `git diff -w --color-moved=zebra --color-moved-ws=allow-indentation-change bc04ecbb8 -- sketches/core-loop/src` and counting non-moved +/- lines per covered file. Selected counts: combat.gd +470/-1090, player_ball.gd +113/-226, parts.gd +40/-244, game.gd +99/-121, screens.gd +72/-142, flow.gd +65/-28, run_state.gd +94/-24, profile.gd +26/-9, progress.gd +9/-9, natural.gd +25/-64, destructibles.gd +15/-14, stage_locks.gd +11/-6, overtime.gd +10/-8.
- Changed lines inside cited functions, comparing each function a page cites at its sync commit and at the tip (scratch tool fnsize.mjs). run 100 lines in 9 functions; rewards 52 in 10; hazards 0; flood 8 in 3; destructibles 124 in 13; earned-save 29 in 7; yard 306 in 14 (188 of them is name-collision noise from `setup`); deferred 558 in 40; weapon 565 in 19; brindle 10 in 2; sound 2 in 1.
- `git log --no-merges bc04ecbb8..HEAD -- <28 covered files>` printed 137 commits, all structure-sweep units (38 on 27 Nov, 68 on 28 Nov, 2 on 29 Nov, 3 on 3 Dec, 26 on 4 Dec).
- `git grep -n -P '\b(park_booking_safe|park_event_state|clear_families|is_park_land_fact)\b' HEAD -- sketches/core-loop` printed 5 callers outside event_director.gd: 4 in presentation/audio.gd (read-only) and 1 in world/events/families.gd:32 (`clear_families`). The flood row's new event_director functions are read-only, and `_park_ground` was renamed `holds_ground`.
- `git grep -n -P '\b(force_unseal|warden_fight_live)\b' HEAD -- sketches/core-loop` shows force_unseal is called only from src/dev/dev_fight.gd:672 and :694. warden_fight_live is a read-only accessor with 5 src readers (codex_banner, reward_ceremony, moss_bubble, screen_busy, world.gd:956). Both matter to the yard row (slice 2).
- `git grep -n -P 'flow\.setup\(' HEAD -- sketches/core-loop/src` printed 1 line: game.gd:310 passes all five hand-ins. So flow.gd's new `_refused()` guard on `launch_from_title`, `_begin_run` and `resume_run` never fires in the game. This affects the run, rewards and earned-save rows.
- `git grep -n -P '\bsuppress_lobbers\b|_next_lobber\s*=' HEAD -- sketches/core-loop` printed 5 lines. The only caller of `suppress_lobbers` is tools/danger_read_capture.gd:144, which wrote `boss._next_lobber = INF` directly at the sync commit. Brindle row.
- Definition search for 33 functions the deferred page names (`git grep -l -P '^\s*(static\s+)?func\s+<name>\b' HEAD -- sketches/core-loop/src`): all are still defined in combat/combat.gd. `_fire` and `_step_line` also match unrelated functions with the same names in other files.
- `git grep -n -P '\b(deal_proc_hit|proc_volley|_proc_volley|bolts\.fire|chain_hit|fire_weapon|\.fire\(|item_proc|_echo|_deferred_procs|on_blast)\b' HEAD -- src/combat/micro_mutations.gd src/combat/hero_hooks.gd` printed 5 lines. hero_hooks.gd:271 and :281 are the Rivet ricochet child bolt (item_proc, bits 0). micro_mutations.gd:227, 270, 369 and 405 are `deal_hit` item_proc calls. This is moved code that the deferred page does not list as covered (slice 2).
- Stale citation on deferred-coverage.md line 35, which says the code 'calls `_hit`'. The only `_hit` left in a covered file is a lambda argument at combat.gd:4046, and the real call is now `deal_hit`. The citation test passes only by that accident (slice 2).
- `git grep -n -P '^static var _\w*(mat|material)\w*' HEAD -- sketches/core-loop/src` printed 30 lines. Two are in covered files, boss/boss.gd:33 `_pickup_materials` and combat/combat.gd:2839 `_exposure_material`, and C35's scope (briefs/scope-r68-c35.md) resets both.
- `node --test scripts/gate/model-receipts.test.mjs` on the scratch clone at tip: 29/29 pass. check:skills (12 skills, 0 findings), check:docs (393 files, 0 failures) and check:project all pass at tip.

**Parts.**
- **Set up and run on the base.** Check out the gate tip; it must include G69 (PR 1570), which changes citedNames. Prepend `export PATH=/opt/homebrew/opt/openjdk/bin:/opt/homebrew/bin:$PATH` and keep the receipt output under artifacts/local. Run the receipt for each of the six rows with `--jar /Users/hanabanana/.local/share/tlc/tla2tools-1.7.4.jar` (about 4 min in all; rewards alone is about 3 min). Each must report the real configs clean at their pinned state counts, every plant caught, and only the `model not synced` list as the failure. Save each row's `model not synced` list. To read changed lines, use `git diff -w --color-moved=zebra --color-moved-ws=allow-indentation-change <sync> <base> -- sketches/core-loop/src` (with moves detected, the combat and parts splits read as moves), plus a per-function before/after diff of every function the page cites. Keep any helper scripts under artifacts/local and do not commit them.
- **hazards-hit-everyone (hazard-coverage.md, sync bc04ecbb8).** Every function the page cites is unchanged. The other changed lines:
- hazard_hits.gd: the group name comes from `Groups.ENEMY`.
- storm_seek.gd: two preload paths moved (combat/hazard.gd, core/speed_tier.gd), and the unread `MIN_TELL_S` was deleted (LEAD-113; the model's MinTell is the Hazard floor).
- natural.gd: the park land-fact audio relay (`_on_world_sound`, `_audio`, `_world_sound`) moved to audio.gd (N1); `EventGround.rectangle` and `PaletteMaterials` replace the old calls; `_root_key` and `_ground_as_planned` go through `terrain.stage_root_key` and `cave_roofs`.
None of this is modelled. Append one dated sync line.
- **flood-never-held (flood-coverage.md, sync 465769205).** event_director.gd changed in four ways:
- `_park_ground` was renamed `holds_ground` (in `_park_capacity` and `_park_clear`).
- `ParkSchema.lead_floor` is now public.
- `PARTICIPATORY` comes from EventKinds.
- Four new public functions: three read-only (`is_park_land_fact`, `park_event_state`, `park_booking_safe`; the last evaluates `_park_capacity`, `_park_route_safe` and `_park_clear` without stepping) and `clear_families`, called from families.gd.
The fill, hold, cap and end steps are unchanged. Append one dated sync line naming the commits read (41eceb580, 713f0f226, a6041938a, c122d0d6c, a5754132c).
- **rewards-banked-once (rewards-coverage.md, sync bc04ecbb8).** Read these changes:
- profile.gd: `_refuse` became the public `disable_saving`; new `save_if_allowed` and `camp_value` / `set_camp_value`.
- progress.gd: every `can_save and not save()` became `not save_if_allowed()`, the same truth table in setup, settle, reconcile_settled, grant_once, return_leaves, _fact and _complete_work_order_now.
- flow.gd: the `_refused()` guard, which only a missing setup hand-in trips; game.gd:310 passes all five.
- run_state.gd: `begin` and `from_entrance_doc`.
- game.gd.
Confirm no earn, settle, grant, reconcile or save step changed order. Append the sync line with the three state counts and 5/5 plants.
- **earned-save-safe (earnedsave-coverage.md, sync bc04ecbb8).** Read the 29 changed lines in cited functions:
- boot.gd `_exit_tree` and `_notification`.
- flow.gd `_begin_run`, `resume_run` and the `_refused()` guard; also flow.gd's new comment line in `_notification` (a quirk tag).
- run_state.gd `restore`, `to_entrance_doc` and `from_entrance_doc`.
Then check that `_flush_save_spend` and `_clear_save_spend` are still reached on every path the page lists. Append the sync line with the four state counts and 7/7 plants.
- **run-always-ends (coverage.md, sync bc04ecbb8).** Read the 100 changed lines in cited functions.
- `screen_key` (68 lines): now in game.gd; compare it with its body at the sync commit, wherever that sat. Confirm that the title, dead and summary keys still reach the same flow calls (`press_start`, `resume_run`, `new_run`, `open_class_select`, `replay_stage`).
- launch_take.gd `_begin` and `play`: `Comfort.reduced_motion` replaces `HighdraftFx.preferred`; the font and icons are handed in.
- flow.gd: `setup` hand-ins, `_refused()`, `show_start_card` returning early with no card, and `_on_enemy_killed`.
- build.gd `_on_gate_chosen`.
- `_input` in pause_menu.gd and screens.gd.
Append the sync line with 1,472 states and 2/2 plants.
- **destructibles-safe (destructibles-coverage.md, sync bc04ecbb8).** Read the 124 changed lines in cited functions:
- destructibles.gd `_pay`: the drop now goes through `_combat.consumables.drop_consumable`. `_shatter` now uses PhysicsLayers.NONE.
- consumable_runtime.gd `drop_consumable`, `reset` and `step`: moved out of combat.gd, with `seed_attempt` replacing the inline seed.
- scrap_field.gd `step`, `lay_out`, `drop` and `drop_cogs`.
- contraptions.gd `reset` and `step`.
- run_state.gd `snapshot` and `restore`.
- augments.gd `_steepest_face`.
- game.gd `aim_along` and the `_physics_process` functions.
Check that the pay-once, cap, line-cut, collider and retry steps are unchanged. Append the sync line with 83,322 states and 9/9 plants.
- **How each sync line is written.** Append each line after the page's last line, under `## Sync history`; that heading must stay the only one, and nothing above it changes unless a live-text name is stale. Use this form: `Sync commit: <full base SHA> (4 December 2026, F6 on the Mac Studio: of the covered files <list> changed since <old sync>; read <commits or functions>; <what changed>; zero <modelled steps> changed; <config> clean in N distinct states, k/k plants caught; in sync)`. syncCommit takes the first 7 to 40 character hex word on the last line, so put the SHA first. The line must not end the file followed by another hex-looking word. Edit nothing above `## Sync history` unless a cited name is stale; if one is, rename it to its live owner in the same commit (the citation test reads only the text above the heading). Add no comments, and change no models, configs or generators. If any row turns out to need a model change, stop that row and report it as BLOCKED with the evidence. The pins live in scripts/gate/model-receipts.mjs, which G69 owns, so a model change cannot fit this unit.
- **Commit and prove.** Commit the six pages. model-receipts refuses to run while anything under the skill folder or src is uncommitted. Rerun the six receipts on the head and paste each PASS line into the pull request. Then run `node --test scripts/gate/model-receipts.test.mjs`, `npm run check:skills`, `npm run check:docs`, `npm run check:project` and `node scripts/ci/format-changed.mjs --base origin/entropy/gate`. Do not run Godot or `npm run sketch:fast`: no file the game loads changes. Say so in the pull request, as G69's brief does.
- **Slice 2, next round: brindle-presses, yard-lock-safe, deferred-effects-safe, weapon-cadence-safe, then sound-arbiter-safe.** Run this after C35 (boss.gd, combat.gd) and C34 (audio.gd) land, so each row drifts only once.
- brindle: 10 changed lines in `_begin_eject` and `_step_scooter`, plus the knockback moved to `ctx.player.shove_now`, the new tool-only `suppress_lobbers`, `fight_phases`, `_pickup_part` (V5) and CONTACT_KINDS moved to BossAttacks. No reel cadence changed.
- deferred and weapon: the combat.gd split into cannon_kit, tally_kit, grapple_mutations, consumable_runtime, micro_mutations and hero_hooks. The sample I read (`_start_attempt`, `_on_player_died`, `_toll`, `_physics_process`) is all renames and delegation. Decide whether to add src/combat/hero_hooks.gd (the Rivet ricochet fires an item_proc child bolt with bits 0) and src/combat/micro_mutations.gd (four item_proc `deal_hit` calls) to the deferred page's covered list. Fix the stale '`_hit`' on deferred-coverage.md line 35 to `deal_hit`.
- yard: `force_unseal` (dev only), `warden_fight_live` (read-only), `claim_overtime_panel(run, _draw_panel)`, stage_locks and overtime moved to PaletteMaterials and Groups, `reset_for_tests`, and the parts.gd -244 move.
Slice 2 also closes LEAD-37 and LEAD-169.

**Left, with reasons.**
- sound-arbiter-safe: C34 changes src/presentation/audio.gd this round; sync it after C34 lands (since ed9db9fcf only ace_sequencer.gd and audio.gd moved; 1 cited function, `_on_ultimate_landed`, differs by 2 lines).
- brindle-presses, yard-lock-safe, deferred-effects-safe and weapon-cadence-safe: slice 2. C35 adds `reset_for_tests` to boss.gd and combat.gd this round, and the combat.gd split is too much to read beside slice 1 in one session.
- Line-number citations in live page text (for example rewards history notes such as `progress.setup` to `:603`): no test checks them; leave them.
- SKILL.md says WeaponCadence has 'no generator script', but models/make-weaponcadence-configs.sh exists, and a model-receipts test requires a generator for every spec. SKILL.md is G69's file this round, so record this as a lead and do not fix it here.
- Receipt JSON files: keep them under artifacts/local as evidence and do not commit them.
- pool.tsv statuses for LEAD-37, LEAD-113 and LEAD-169: the Gate owns the records.

**Done looks like.** - On the pushed head, each of the six rows prints PASS from `node scripts/gate/model-receipts.mjs --row <row>` on the Mac: run-always-ends, rewards-banked-once, earned-save-safe, hazards-hit-everyone, flood-never-held and destructibles-safe.
- Each of the six coverage pages ends with one new dated `Sync commit: <base SHA> (...)` line. It names the covered files that changed, what was read, the state counts and the plants caught.
- `git diff --stat <base> HEAD` lists only those six pages.
- Nothing above `## Sync history` changed except any stale name fixed to its live owner.
- model-receipts.test.mjs, check:skills, check:docs, check:project and format-changed are green.
- The pull request lists the remaining failing rows and why: sound waits for C34; brindle, yard, deferred and weapon wait for slice 2 after C35.

**Focused tests.**
- node scripts/gate/model-receipts.mjs --out artifacts/local/f6-receipts --row <row> --jar /Users/hanabanana/.local/share/tlc/tla2tools-1.7.4.jar for each of: run-always-ends, rewards-banked-once, earned-save-safe, hazards-hit-everyone, flood-never-held, destructibles-safe (about 4 min in all on the Mac Studio at 4 workers)
- node --test scripts/gate/model-receipts.test.mjs
- npm run check:skills
- npm run check:docs
- npm run check:project
- node scripts/ci/format-changed.mjs --base origin/entropy/gate

**Risks.**
- A covered-file change merged between the writer's base and stacking reopens drift. At stacking, the Gate reruns the six receipts on the merged stage (about 4 min).
- G69 (PR 1570, merged on entropy/gate after this tip) widens citedNames to plain calls such as `dead()` and lower-case dotted names. F6 must base on a gate tip that includes it, or any live-text rename it makes may fail the citation test after the merge.
- syncCommit reads the first 7 to 40 character hex word on a page's last non-empty line. Each new line must start with the SHA, so that no earlier hex-looking token is read first.
- If slice 2 does not follow, LEAD-37 and LEAD-169 stay open. The four combat and boss receipts keep failing on drift alone; their real runs are clean.
- Rewards' 19,042,013-state config takes about 3 min. Another TLC or Godot load on the Mac slows it, but the receipt's 30-minute timeout leaves a wide margin.

**Not settled.**
- I did not read every changed line of the slice-1 files. I sampled flow.gd, profile.gd, progress.gd, event_director.gd, the hazard files, stage_locks, overtime, launch_take, destructibles.gd and game.gd's `screen_key`. game.gd (+99/-121 not moved), screens.gd (+72/-142), run_state.gd (+94/-24), player_ball.gd (+113/-226) and boot.gd (+11/-69) are left for the writer.
- Whether src/combat/hero_hooks.gd and src/combat/micro_mutations.gd belong on the deferred page's covered list. This is a slice-2 decision; the code moved from combat.gd, which is covered.
- Whether the Gate prefers to fold brindle-presses (10 changed lines) into slice 1 and accept a re-drift when C35 changes boss.gd.
- Whether any slice-1 page cites a name that now exists only by accident, as `_hit` does on the deferred page. The function-body comparison found no cited function missing from the covered files for the six slice-1 rows, but it did not check cited variables.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- W13 has to edit sketches/core-loop/src/world/contraptions.gd, which is a covered file of destructibles-safe. Line 675 calls `RecipeProps.slot_material(...)` and line 680 calls `view.set_meta(RecipeProps.META_FADE, true)`. W13 moves `META_FADE`, `is_slot_role` and `slot_material` out of src/presentation/recipe_props.gd, and its rules say every caller moves in the same commit. Search: `git grep -n -P '\b(META_FADE|is_slot_role|slot_material|RecipeProps|recipe_props)\b' origin/entropy/gate -- src/world/contraptions.gd src/world/sluice_valves.gd src/world/scatter.gd src/world/rescue_site.gd src/world/park/park_recipes.gd` printed 23 lines. Two of them (contraptions.gd:675 and :680) use the helpers W13 moves; the others in contraptions.gd use `RecipeProps.base` and `shells`. Whichever unit lands second, destructibles-coverage.md's sync line is out of date again, so the receipt fails on drift.
- Not an F6 file, but the Gate should know: sketches/core-loop/src/presentation/graphics_preset.gd:210 reads `RecipeProps.META_FADE`, so W13 edits it. The same file holds `static var _materials` at line 28, which falls in C35's static-cache sweep. W13 and C35 may both claim graphics_preset.gd.

**Claims in the scope that are wrong.**
- The scope says 'W13, D22, G70, G71, T57 and C35 change none of their covered files' and that each of the six rows 'ends PASS and stays PASS through round 69'. That is wrong for destructibles-safe: W13 must change contraptions.gd lines 675 and 680, and that file is covered by destructibles-safe. The other five rows hold. I checked their 17 covered files (build, flow, run_state, game, launch_take, pause_menu, screens, profile, progress, run_store, safe_store, boot, silt_boil, hazard_hits, natural, storm_seek, event_director) against what W13, C35 and D22 touch and found no overlap.
- The scope says slice 1 closes LEAD-113 and the consumable_runtime.gd part of LEAD-169. Both depend on the destructibles row: context.gd is covered only by destructibles-coverage.md, and so is consumable_runtime.gd, since the deferred page does not list it. If destructibles moves out of slice 1, only the game.gd, screens.gd and storm_seek.gd parts of LEAD-113 close, and LEAD-169 stays fully open.
- Not wrong, but out of date: the scope treats G69 as merged after the tip, and T55 has landed too. origin/entropy/gate is now at df9cb98d9, 11 commits after b483ae7ed. Those commits change no src file and no coverage page; `git diff --name-only b483ae7ed origin/entropy/gate` lists only SKILL.md, model-receipts.mjs and its test, sketch-lint and its test, two tests and the records. Drift per row at the gate head equals the scope's lists exactly; I recomputed `git diff --name-only <sync> origin/entropy/gate -- <covered>` for all six rows.

**Overlap with the unit in flight.**
- No round-68 unit holds F6. G69 (SKILL.md, model-receipts.mjs) landed as PR 1570 and T55 landed as PR 1571. C34 touches only the sound row's audio.gd and none of the 25 slice-1 covered files. G68 and T56 touch scripts and tests only.
- Round 69, W13 against F6: no file is owned twice, but there is a drift conflict on destructibles-safe through src/world/contraptions.gd (see missed_callers). W13 should land first, and destructibles should sync after it.
- Round 69, C35 against F6: no overlap with slice 1. Of the slice-1 covered files, only scrap_field.gd has static caches (`_pickup_mesh_cache`, `_recovery_mesh_cache`, `_cog_model`, `_ground_plates`). `ScrapField.reset_for_tests()` already clears them, and test_batch_driver.gd:243 calls it, so C35 has nothing to change there. C35 does reopen drift on the slice-2 rows through boss.gd and combat.gd, as the scope says.
- Round 69, D22 against F6: no overlap. `CITING` in tests/unit/code_citations_case.gd lists no formal coverage page, and D22's files are code_citations_case.gd, CUSTOMIZE.md, hero_assets.gd and cosmetic_wear.gd. G70 (Node scripts), G71 (music Python tools) and T57 (tests asset_* to enemy_hooker*) touch no covered file and no coverage page.
- Round 69, outside F6: W13 and C35 may both need src/presentation/graphics_preset.gd.

**The plan the check recommends.** Make slice 1 five rows, all safe to sync this round: run-always-ends (coverage.md), rewards-banked-once (rewards-coverage.md), earned-save-safe (earnedsave-coverage.md), hazards-hit-everyone (hazard-coverage.md) and flood-never-held (flood-coverage.md). F6 then owns those five pages only. Move destructibles-safe (destructibles-coverage.md) into slice 2 with brindle, yard, deferred and weapon. Slice 2 runs after W13 (contraptions.gd) and C35 (boss.gd, combat.gd) land, so each page drifts once and is read once. The five rows take about 3.5 min of TLC on the Mac; rewards alone is about 3 min. If the Gate wants destructibles this round, the only safe order is: stack W13 first, then have F6 base on a tip that includes W13, read W13's two-line change at contraptions.gd:675/680 (a material lookup and a fade meta tag, neither modelled), and use that tip's SHA as the destructibles sync commit. LEAD-113 then closes in part (game.gd, screens.gd and storm_seek.gd). The context.gd part and LEAD-169 close with slice 2. The rest of the scope stands. I checked the claims I could cheaply: progress.gd's `save_if_allowed` keeps the old `can_save and not save()` truth table (profile.gd:106-109 returns true when saving is off), and boot.gd's -69 lines come mostly from G23's comment strip (6d0123ea4).

**What the brief must carry.**
- Base: origin/entropy/gate at df9cb98d9 or later, with G69 and T55 landed. Confirm it with `git rev-parse HEAD` before the first write and stop on a mismatch. Use that base SHA, in full, as each page's new sync commit.
- Files owned: the five pages coverage.md, rewards-coverage.md, earnedsave-coverage.md, hazard-coverage.md and flood-coverage.md under .agents/skills/scrapkeep-verify-formal/references/. destructibles-coverage.md waits for W13 (contraptions.gd:675 and :680) and C35. If the Gate keeps it in F6, the brief must say F6 stacks after W13 and that the destructibles sync SHA is a commit that includes W13.
- Each new sync entry is one physical line: no wrapping, nothing non-empty after it. It is the page's last non-empty line, and it starts `Sync commit: <40-hex SHA>`. syncCommit reads the first 7 to 40 character hex word of the last non-empty line, so a wrapped entry would make the page report no sync commit or the wrong one.
- Do not run the models/make-*-configs.sh generators. The receipt reads the committed .cfg files. If the writer does run one, `git status` must show no change under models/, or nothing is committed from it.
- Before the 3.5-minute TLC runs, prove the drift is gone after the commit with a quick check: for each page, `git diff --name-only <new sync> HEAD -- <files above ## Sync history>` must print nothing. Then run the receipts. model-receipts refuses to run while anything under the skill folder or src is uncommitted.
- Write the run lines in zsh form: `export PATH=/opt/homebrew/opt/openjdk/bin:$PATH; node scripts/gate/model-receipts.mjs --out artifacts/local/f6-receipts --row <row> --jar $HOME/.local/share/tlc/tla2tools-1.7.4.jar`, each in the foreground to completion. Never end a turn with TLC still running in the background.
- This settles the scope's fourth open question for the six pages: every cited name has a definition in a covered file, or is a real string key or engine property. The four with no definition are `boss_won` (the value of flow.gd BOSS_WON_KEY), `write_failed` (the value of run_store.gd REFUSED_WRITE), `auto_accept_quit` (the boot.gd SceneTree property) and `run_ended`. So no live-text rename is expected. If one turns up, rename it to its live owner in the same commit, and check it against G69's narrower citedNames, which skips backticked `x.gd` names and capitalised dotted names.
- Checks: node --test scripts/gate/model-receipts.test.mjs, npm run check:skills, npm run check:docs (it also runs check-agents, which scans .agents references for retired astack and script tokens), npm run check:project, and node scripts/ci/format-changed.mjs --base origin/entropy/gate. No Godot, and no sketch:fast: no file the game loads changes. Say so in the pull request.
- Report in the pull request: each row's PASS line with its state counts and plants caught; the rows still failing and why (sound waits for C34; destructibles, brindle, yard, deferred and weapon wait for slice 2 after W13 and C35); and the model and effort that ran. LEAD-113 closes only in part (game.gd, screens.gd and storm_seek.gd). Its context.gd part and all of LEAD-169 go with slice 2.
- At stacking, the Gate reruns the five receipts on the merged stage, about 3.5 min. Any round-69 unit stacked between F6's base and its merge that touches one of the 17 covered files reopens drift. None is planned.
