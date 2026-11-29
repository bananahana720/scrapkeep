# Scope of unit C13, round 42

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C13 (LEAD-228): combat stops loading the boss hazard and attack modules. src/boss/hazard.gd and src/boss/boss_attacks.gd move to src/combat with git mv, so their .uid files follow. Every res:// path moves in the same commit, and the two cannon_kit/relic_swaps -> boss/hazard.gd L20 entries are deleted. mind_attacks.gd and boss_model.gd stay where they are.

**Why.** Both files sit low in the dependency graph and load nothing above combat. hazard.gd loads only core/palette.gd, combat/threat_grammar.gd, combat/warning_bound.gd and boss/boss_attacks.gd, and it uses boss_attacks only for flat(), 7 times. boss_attacks.gd loads only movement/tuning.gd. Neither has a class_name, neither is on the L16 loop list, and neither reads Arena, Rules or presentation. Their users sit in combat (2), world (5), boss (4) and presentation (sound_twins' row strings), so combat is the lowest layer that uses them. combat already holds their peers, telegraph.gd and threat_grammar.gd. This is TADR-014's "move it down" fix and adds no layer.

Other fixes considered:
- A hand-in from game.gd or combat.gd. Nothing above cannon_kit owns the Cannon's hazards, so this adds plumbing to every test that builds the kit.
- Moving only hazard.gd. That creates a new upward pair, combat/hazard.gd -> boss/boss_attacks.gd. The rename rule does not excuse it, because the old pair was not upward.
- Copying flat() into hazard.gd. That gives one fact two homes, and boss_owners_test bans a _flat in hazard.gd.

The move is mechanical: 60 files, 72 lines, one string each, plus 4 renames and 1 small test fix.

What it buys:
- L20 goes from 256 to 254, and combat->boss pairs from 7 to 5.
- combat and world stop loading src/boss for the shared warned-ground node. That is what makes the boss module optional for them.
- The CONTRACTS.md "one boss-to-combat seam" note retires.

I checked this on a scratch git copy of the tip. Before the change, lint passed with L20=256 and L16=112. After the git mv and the path rewrite, lint reported exactly 2 "no longer offends" findings. After `--write-baseline`, it passed with L20=254, L16=112 and every other list unchanged. It also passed with `--base` against the pre-move commit.

The value is modest: the 5 remaining pairs (4 loads of mind_attacks.gd and 1 of boss_model.gd) stay. mind_attacks.gd cannot follow now. It loads boss/arena.gd (FLOOR_R, the default in 8 signatures; arena.gd itself has 6 L20 pairs into presentation and world) and boss/boss_rules.gd (CONTACT_KINDS). It is also the Mind's own deck, with its anthem constants.

**Files it would change.**
- sketches/core-loop/src/boss/hazard.gd -> sketches/core-loop/src/combat/hazard.gd (git mv; its one changed line is preload of boss_attacks path)
- sketches/core-loop/src/boss/hazard.gd.uid -> sketches/core-loop/src/combat/hazard.gd.uid (git mv, uid://mymd8bg2wfqw unchanged)
- sketches/core-loop/src/boss/boss_attacks.gd -> sketches/core-loop/src/combat/boss_attacks.gd (git mv, content unchanged)
- sketches/core-loop/src/boss/boss_attacks.gd.uid -> sketches/core-loop/src/combat/boss_attacks.gd.uid (git mv, uid://wvmcde60oasm unchanged)
- sketches/core-loop/src/boss/boss.gd
- sketches/core-loop/src/boss/mind.gd
- sketches/core-loop/src/boss/mind_attacks.gd
- sketches/core-loop/src/boss/waking.gd
- sketches/core-loop/src/boss/waking_attacks.gd
- sketches/core-loop/src/combat/cannon_kit.gd
- sketches/core-loop/src/combat/relic_swaps.gd
- sketches/core-loop/src/presentation/sound_twins.gd
- sketches/core-loop/src/world/contraptions.gd
- sketches/core-loop/src/world/sluice_valves.gd
- sketches/core-loop/src/world/events/industrial.gd
- sketches/core-loop/src/world/events/rubble_fall.gd
- sketches/core-loop/src/world/events/storm_seek.gd
- sketches/core-loop/tools/attack_sheet_core.gd
- sketches/core-loop/tools/danger_read_capture.gd
- sketches/core-loop/tools/impact_frame_bench.gd
- sketches/core-loop/tools/power_read.gd
- sketches/core-loop/tests/boss_charge_tear_test.gd
- sketches/core-loop/tests/boss_lead_line_brindle_ram_test.gd
- sketches/core-loop/tests/boss_lead_line_brindle_test.gd
- sketches/core-loop/tests/boss_owners_test.gd
- sketches/core-loop/tests/boss_scaling_test.gd
- sketches/core-loop/tests/boss_telegraph_test.gd
- sketches/core-loop/tests/boss_weak_parts_test.gd
- sketches/core-loop/tests/boss_weak_points_test.gd
- sketches/core-loop/tests/bot_brindle_rings_test.gd
- sketches/core-loop/tests/bot_charge_read_test.gd
- sketches/core-loop/tests/brindle_charge_turn_test.gd
- sketches/core-loop/tests/cannon_kit_test.gd
- sketches/core-loop/tests/challenge_dials_brindle_test.gd
- sketches/core-loop/tests/challenge_dials_test.gd
- sketches/core-loop/tests/colour_cvd_test.gd
- sketches/core-loop/tests/danger_read_grammar_test.gd
- sketches/core-loop/tests/dress_arb_yard_test.gd
- sketches/core-loop/tests/eject_mark_test.gd
- sketches/core-loop/tests/grapple_sluice_valve_test.gd
- sketches/core-loop/tests/hazard_land_test.gd
- sketches/core-loop/tests/hazard_repaint_test.gd
- sketches/core-loop/tests/impact_frame_cost_test.gd
- sketches/core-loop/tests/live_ring_motion_test.gd
- sketches/core-loop/tests/mind_arena_bound_test.gd
- sketches/core-loop/tests/mind_attack_families_test.gd
- sketches/core-loop/tests/mind_escape_guarantee_test.gd
- sketches/core-loop/tests/mind_fight_test.gd
- sketches/core-loop/tests/player_fx_test.gd
- sketches/core-loop/tests/ram_warning_test.gd
- sketches/core-loop/tests/threat_grammar_test.gd
- sketches/core-loop/tests/threat_landing_depth_test.gd
- sketches/core-loop/tests/threat_sites_test.gd
- sketches/core-loop/tests/threat_sound_test.gd
- sketches/core-loop/tests/w1_stall_replay_test.gd
- sketches/core-loop/tests/w45_cannon_relics_test.gd
- sketches/core-loop/tests/waking_attack_fight_test.gd
- sketches/core-loop/tests/waking_attacks_test.gd
- sketches/core-loop/tests/waking_fight_test.gd
- sketches/core-loop/tests/warden_mind_brace_test.gd
- sketches/core-loop/tests/warning_bound_containment_test.gd
- sketches/core-loop/tests/warning_bound_park_ground_test.gd
- sketches/core-loop/tests/way_out_paint_test.gd
- scripts/sketch-lint.baseline.json (2 L20 lines removed, via --write-baseline)
- sketches/core-loop/CONTRACTS.md (lines 473 and 498)
- sketches/core-loop/design-v3/LEGIBILITY.md (lines 52 and 68)
- sketches/core-loop/src/combat/README.md (Files table)
- docs/art/reference/GROUNDING.md (line 366)
- sketches/core-loop/design-v3/research/attack-reads/ATTACK-READS.md (lines 15 and 117)

**Searches it ran.**
- All in -C /Users/hanabanana/projects/scrapkeep/artifacts/local/wt-entropy/probe at TIP=da7617bcd867a35f0112894fed60d6110cf068a0.
- git grep -n -P 'res://src/boss/' TIP -- sketches/core-loop/src/combat -> 9 lines in 5 files: cannon_kit.gd:8 (hazard) and :10 (mind_attacks); combat.gd:29 (mind_attacks); mind_hand.gd:5 (boss_model); relic_swaps.gd:9 (hazard) and :10 (mind_attacks); ultimate.gd:1048, :1075, :1083 (inline mind_attacks). This matches the LEAD-228 row.
- git grep -n -P 'boss/hazard\.gd' TIP -> 12 src files: boss.gd, mind.gd, waking.gd and waking_attacks.gd in boss; cannon_kit.gd and relic_swaps.gd in combat; contraptions.gd, sluice_valves.gd and events/industrial.gd, rubble_fall.gd, storm_seek.gd in world; presentation/sound_twins.gd with 2 row strings (lines 59 and 168). Also 4 tools (attack_sheet_core.gd PATHS, danger_read_capture, impact_frame_bench, power_read), about 39 tests (one is the '# fast-lane sources:' header in boss_lead_line_brindle_ram_test.gd:3; the keys at threat_sites_test.gd:80 and :88; boss_owners_test.gd:57 and :75), and Markdown files.
- git grep -n -P 'boss/boss_attacks\.gd' TIP -> 4 src files (hazard.gd:3, mind.gd:6, mind_attacks.gd:3, waking_attacks.gd:3) and 7 tests (boss_owners, mind_arena_bound, mind_attack_families, mind_escape_guarantee, mind_fight, waking_attacks, waking_fight). 0 tools, 0 scripts.
- git grep -l -P 'res://src/boss/(hazard|boss_attacks)\.gd' TIP -> 60 files (14 src, 42 tests, 4 tools), 72 lines. No file in tests/doubles, tests/support or tests/unit.
- uid: hazard.gd.uid = uid://mymd8bg2wfqw and boss_attacks.gd.uid = uid://wvmcde60oasm. git grep -F on each uid -> 0 hits outside the .uid files.
- class_name: neither file has one. hazard.gd is 'extends Node3D' and boss_attacks.gd is 'extends RefCounted'.
- git grep -l -P 'hazard\.gd|boss_attacks\.gd' TIP -- '*.tscn' '*.tres' '*.json' '*.cfg' '*.import' -> only scripts/sketch-lint.baseline.json (2 L20 lines, 579 and 628). registry.d and project.godot: 0. src/core, src/ui and game.gd name no boss/hazard path (only worlds.gd's boss scripts and game.gd's arena.gd and boss.gd). No save, profile, scene or registry row stores either path.
- git grep on scripts/ -> 0 references besides the baseline. scripts/sketch-smoke.test.mjs:1481 writes an unrelated temporary fixture called hazard.gd. sketch-fast.timings.json has only run_log_boss_attacks_test, a different test.
- git grep -P '\]\([^)]*(hazard|boss_attacks)\.gd' TIP -> 0 Markdown links, so check:docs does not fail on stale prose. Markdown files naming the old path in text: BACKLOG.md 1, GROUNDING.md 1, CONTRACTS.md 1 (plus the seam bullet at 498 by file name), LEGIBILITY.md 2, ATTACK-READS.md 2, W13-INTEGRATION*.md 6, structure-sweep survey pages 11.
- git grep for dynamic path builds ('src/boss/" +', 'src/boss/%s', '"hazard.gd"') -> 0 in code.
- Formal skill pages (.agents/skills/scrapkeep-verify-formal/references/hazard-coverage.md, brindlereel-coverage.md) name Hazard.step and StormSeek.step by class and function, never by path -> no edit.
- Baseline lists: sketch-lint.baseline.json has L16=112 entries and L20=256. Neither moving file is on any list except the 2 L20 pairs. Both stay on the lowest layers, so no new L20 pair forms (boss->combat, world->combat and presentation->combat all point down).
- Folder scans over src/combat that would newly see the two files: dress_coverage_test.gd:187 and :206 (roster_* files only); telegraph_timing_reactor_test.gd:303 (a report, not a gate; 0 warn_seconds=, WINDUP or WARN in either file); tests/unit/combat_helper_owners_case.gd (get("radius"), overdrive_for, part_synergy_info, the RETIRED declarations, POSTURE_FIGHT, PRIVATE_PROBE: 0 hits each); flash_comfort_case.gd SCAN_DIRS (ASSIGN emission_energy_multiplier|light_energy|flash_color: 0 hits); world_constants_case.gd (WORLD_LAYER|BALL_LAYER|WORLD_MASK: 0 hits); warden_reach_ins_case.gd (filtered to Warden owner files, no effect). ui_leaves_case.gd and threat_sites_test.gd FOLDERS already scan both combat and boss.
- boss_owners_test tokens in src/combat: 'func _clear(' is also in churn_ground.gd:94 and rivet_kit.gd:1736, and 'static func _flat(' is in 6 combat files. So the test must append the two moved files to its src/boss scan, not scan all of src/combat.
- MindAttacks callers in src: mind.gd:461 (commit_safe, passes PAD_RADIUS) and cannon_kit.gd:58 (commit, passes radius). Both pass radius explicitly. Remaining tests call it in 8 test files (not counted per argument). mind_attacks.gd loads boss/arena.gd (FLOOR_R = 44.0) and boss/boss_rules.gd (CONTACT_KINDS, the same list as combat.gd:65).
- Scratch check: git archive of TIP (scripts plus sketches/core-loop) into /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/c13-lint, with its own git init. 'node scripts/sketch-lint.mjs --sketch core-loop' -> pass, L20=256, L16=112. git mv of the 4 files plus perl s#res://src/boss/(hazard|boss_attacks)\.gd#res://src/combat/$1.gd#g -> 60 files, +72 -72, 0 old paths left. Lint -> exactly 2 BASELINE 'no longer offends' findings (cannon_kit and relic_swaps -> boss/hazard.gd). --write-baseline -> only those 2 lines deleted. Lint -> pass with L20=254, L16=112, all other counts unchanged (L1=15 L3=2 L4=1 L11=53 L14=178 L15=124 L19=75 L21=1 L22=1 L23=2 L24=4, words W6=27 W7=1). --base pre-move commit -> pass.

**Parts.**
- **Move the two files down (one commit with every part below).** Run `git mv sketches/core-loop/src/boss/hazard.gd sketches/core-loop/src/combat/hazard.gd` and the same for hazard.gd.uid, boss_attacks.gd and boss_attacks.gd.uid. Keep the file names and the const names (Hazard, BossAttacks) at every caller: a rename would touch the BossAttacks const in 12 files for no layer gain. Then rewrite every string with `git grep -l -z -P 'res://src/boss/(hazard|boss_attacks)\.gd' -- sketches/core-loop | xargs -0 perl -pi -e 's#res://src/boss/(hazard|boss_attacks)\.gd#res://src/combat/$1.gd#g'`. That covers 60 files and 72 lines: preloads, sound_twins.gd's 2 'script' row strings, attack_sheet_core.gd PATHS['hazard'], threat_sites_test.gd AUDIT and FACTORIES keys, the boss_owners_test.gd expected paths, and the tool-read '# fast-lane sources:' header in boss_lead_line_brindle_ram_test.gd. Afterwards `git grep -n -P 'res://src/boss/(hazard|boss_attacks)\.gd' HEAD -- sketches/core-loop` must print 0. Do not leave a forwarding file at the old path; unit U3 is the precedent.
- **boss_owners_test follows the move.** In sketches/core-loop/tests/boss_owners_test.gd `_check_attack_owners`, `var boss_files := _src_files("res://src/boss")` no longer contains the two files, so the expected owners [combat/hazard.gd] at :57 and [combat/boss_attacks.gd] at :70 would come back empty. Append exactly the two moved paths: `boss_files.append_array(["res://src/combat/hazard.gd", "res://src/combat/boss_attacks.gd"])`. Use append_array, not `+`, so the Array[String] stays typed for `_owners_of(token, paths: Array[String])`. The set of scanned files is then the same as before the move, so no check loosens. Do not scan all of src/combat: churn_ground.gd and rivet_kit.gd define `func _clear(`, and six combat files define `static func _flat(`. Only the label strings that say 'in src/boss/' may change, for example to 'in the boss attack scripts'. Leave `_check_waking_mind_boundary` and `_check_dress_and_cleanup_owners` alone.
- **Lint list shrinks.** Run `npm run sketch:lint -- --write-baseline`. It deletes exactly the two lines `sketches/core-loop/src/combat/cannon_kit.gd -> sketches/core-loop/src/boss/hazard.gd` and `sketches/core-loop/src/combat/relic_swaps.gd -> sketches/core-loop/src/boss/hazard.gd` (L20 256 -> 254). Check that `git diff scripts/sketch-lint.baseline.json` shows only those 2 deletions. L16 stays at 112.
- **Live pages name the new home.** In sketches/core-loop/CONTRACTS.md:473, change `src/boss/hazard.gd` to `src/combat/hazard.gd`. The bullet at :498 ('`hazard.gd` preloads `combat/threat_grammar.gd`. It is the one boss-to-combat preload, kept on purpose...') is no longer true. Rewrite it in one plain sentence: the boss hazard and the combat telegraph both live in src/combat and share the grammar. In design-v3/LEGIBILITY.md:52 and :68, and in design-v3/research/attack-reads/ATTACK-READS.md:15 and :117, change `src/boss/hazard.gd` / `boss/hazard.gd` to the combat path. In docs/art/reference/GROUNDING.md:366, change `boss/hazard.gd:6` to `combat/hazard.gd:6`. In src/combat/README.md's Files table, add one row each for `hazard.gd` (the boss's and the stage's committed warned-ground node, drawn through threat_grammar.gd) and `boss_attacks.gd` (the boss attack decks' shared pick, recommit, escape-point and coverage helpers). Then run `npm run check:docs` and `npm run check:project`.

**Left, with reasons.**
- mind_attacks.gd stays in src/boss. It loads boss/arena.gd for FLOOR_R, the default radius in 8 signatures (commit_any, commit, commit_safe, away_lane, lane, split_lane, rush, plate). arena.gd carries 6 L20 pairs into presentation and world, so moving mind_attacks.gd down would add a new upward pair, combat/mind_attacks.gd -> boss/arena.gd, that no rename excuses. It also reads boss_rules.gd CONTACT_KINDS (as VERBS) and holds the Mind's anthem constants, which are boss content. Its 4 combat pairs (cannon_kit, relic_swaps, combat.gd BRACE_MULT, ultimate.gd FAMILIES and RUSH_HALF_BAND) need their own design decision. Both src callers of its commit functions (mind.gd:461, cannon_kit.gd:58) pass radius explicitly, which makes a later hand-in of FLOOR_R cheap.
- mind_hand.gd -> boss/boss_model.gd stays, for the C12 scope's reasons: the director and the parks also spawn the hand, and boss_model.gd loads presentation/bake_look.gd and ink_outline.gd.
- ultimate.gd's three inline preloads of mind_attacks.gd: the pair stays either way.
- The stale comment at tests/consumed_light_test.gd:56 ('# src/boss/hazard.gd MOLTEN, a const on a Node script, copied.'). Writer rule 5 bars editing it, and the comment judge would read a changed comment line as added. List it for a later tests-root comment slice.
- Dated records stay as written: BACKLOG.md:6831 (FX-27 row), W13-INTEGRATION.md, W13-INTEGRATION-2.md, W13-INTEGRATION-3.md, the structure-sweep survey pages (boss-movement-build.md, combat.md, world.md, tools-tests.md), pool.tsv, docs/decisions.tsv, and TADR-014's snapshot count tables. The Gate writes the pool and lead rows.
- ARCHITECTURE.md rows 16 and 18 do not name either file, so no edit.
- Formal skill pages name Hazard.step and StormSeek.step by class, not path, so no edit.
- Renaming boss_attacks.gd to a combat-neutral name: it touches the BossAttacks const in 12 files and gives no layer gain.

**Done looks like.** The four renames show as {boss => combat}. `git grep -n -P 'res://src/boss/(hazard|boss_attacks)\.gd' HEAD -- sketches/core-loop` prints 0. `git grep -n -P 'res://src/boss/' HEAD -- sketches/core-loop/src/combat` prints 7 lines in 5 files: cannon_kit.gd:10, combat.gd:29, mind_hand.gd:5, relic_swaps.gd:10, and ultimate.gd x3, all mind_attacks or boss_model. The only content change to the moved files is hazard.gd's preload of res://src/combat/boss_attacks.gd. `npm run sketch:lint` passes with L20=254 and L16=112, every other count unchanged. The baseline diff is exactly 2 deleted L20 lines. boss_owners_test scans the same files as before and passes with the new owner paths. The live docs (CONTRACTS.md, LEGIBILITY.md, ATTACK-READS.md, GROUNDING.md, combat/README.md) name src/combat/hazard.gd, and the 'one boss-to-combat preload' note is gone. No comment is added or edited apart from the tool-read '# fast-lane sources:' header path. No test expectation changes except the owner path the move requires. No package.json edit. Nothing a player sees or hears changes. One commit holds the move and every caller, because lint and Godot loads fail between the steps.

**Focused tests.**
- sketches/core-loop/tests/boss_owners_test.gd
- sketches/core-loop/tests/threat_sites_test.gd
- sketches/core-loop/tests/hazard_land_test.gd
- sketches/core-loop/tests/hazard_repaint_test.gd
- sketches/core-loop/tests/boss_telegraph_test.gd
- sketches/core-loop/tests/cannon_kit_test.gd
- sketches/core-loop/tests/w45_cannon_relics_test.gd
- sketches/core-loop/tests/mind_attack_families_test.gd
- sketches/core-loop/tests/mind_escape_guarantee_test.gd
- sketches/core-loop/tests/mind_fight_test.gd
- sketches/core-loop/tests/waking_attacks_test.gd
- sketches/core-loop/tests/waking_fight_test.gd
- sketches/core-loop/tests/grapple_sluice_valve_test.gd
- sketches/core-loop/tests/threat_sound_test.gd
- sketches/core-loop/tests/sound_twins_test.gd
- sketches/core-loop/tests/sound_own_recipes_test.gd
- sketches/core-loop/tests/attack_sheet_test.gd
- sketches/core-loop/tests/every_script_compiles_test.gd
- sketches/core-loop/tests/unit_suite_test.gd (runs combat_helper_owners_case, flash_comfort_case, world_constants_case, ui_leaves_case over the new combat folder)
- npm run sketch:lint after --write-baseline, then npm run sketch:lint -- --base origin/entropy/gate
- npm run check:docs and npm run check:project (Markdown changed)
- one plain `npm run sketch:fast -- --base origin/entropy/gate`. It will pick the 42 edited tests and the folder scanners; expect over ten minutes, so use the nohup + caffeinate -w pattern from writer rule 8

**Risks.**
- Any unit that lands after C13 with a new load of `res://src/boss/hazard.gd` or `boss_attacks.gd` breaks at script load: preloading a missing file is a parse error. After merging, the Gate reruns `git grep -n -P 'res://src/boss/(hazard|boss_attacks)\.gd'` on the new tip and expects 0.
- Godot import state: moved scripts need a fresh import in the writer's checkout (`node scripts/import-stamp.mjs import` under the scratch HOME), or stale .godot caches give false reds. Never copy a .godot folder from another checkout.
- boss_owners_test: concatenating `_src_files(...) + [...]` can yield an untyped Array that `_owners_of(paths: Array[String])` rejects at runtime. Use append_array. I did not run Godot to confirm the exact behaviour of `+` on typed arrays in 4.7.2.
- sound_twins.gd rows carry the path as data. sound_twins_test opens the script at that path and looks for the `_paint(reshaped)` token in `step`. The rewrite covers both rows (lines 59 and 168), but a hand edit that misses one makes that test red.
- The sketch:fast selection is large (42 edited tests plus src scanners plus users of 14 edited src files), so it will be slow. telegraph_timing_reactor_test's pack-warn report loads every combat script and now also loads hazard.gd and boss_attacks.gd. It adds no row (neither file has warn_seconds=, WINDUP or WARN), and it is not gated.
- Possible file-level overlap with S9 (SOUND-06): cannon_kit.gd:420-422 cannon_audio(), waking.gd:938, and the `_game.presentation.audio` lookups in cannon_kit_test.gd:539, threat_sound_test.gd:40 and boss_charge_tear_test.gd:64 are audio lookups S9 may change. C13 edits only the preload lines (cannon_kit.gd:8, waking.gd:10, and line 5-15 of those tests), so git should merge both cleanly.
- Possible overlap with T12 (TT-03, static resets): colour_cvd_test.gd calls reset_for_tests, and boss.gd has a static var. C13 changes one preload line in each.
- No file-level overlap with G30 (LEAD-219): it changes the fast check's selection in scripts/ and the test stand-ins in tests/doubles, and C13 touches none of those. No overlap with H3 (CORE-19): src/game.gd and the settings UI are not in C13's list.
- Landing order: land C13 last of this round's five, after S9 and T12. Its change is a mechanical rewrite the writer or Gate can rerun on any tip in seconds, and landing it last means no later unit can bring back a load of the old path. If another unit also rewrites scripts/sketch-lint.baseline.json, regenerate it on merge.

**Not settled.**
- I did not run Godot. The boss_owners_test edit, the compile of the 60 rewritten files and every focused test are unverified at runtime; only the lint was run, on a scratch copy at /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/c13-lint.
- Whether the open FX-27 row in BACKLOG.md:6831 should name the new path (it is a task definition that is still partly open) or stay as a dated record. I put it under leave; the Gate may prefer to update it.
- Whether the Gate wants ATTACK-READS.md (a research page with line references) updated or left as dated research. I listed it as live because its section 9 instructs future owners.
- The stale path in the consumed_light_test.gd:56 comment: leave it for a comment slice (my plan), or let this unit delete or update it with the Gate's leave.
- S9's and T12's actual file lists: I inferred the overlap from their pool rows and the audio and static-reset lines in C13's files, not from their plans.
- Whether boss_attacks.gd should later get a combat-neutral name. I kept the name to avoid touching 12 const lines.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- No missed code caller. I reran the search at da7617bcd: `git grep -l -P 'res://src/boss/(hazard|boss_attacks)\.gd'` finds 60 files and 72 lines (14 src, 4 tools, 42 tests), and they match the scope's list exactly (diffed with `diff`). Searches that found nothing: uid:// refs outside the .uid files (0), .tscn/.tres/.import/.cfg/project.godot/registry.d/assets/registry.json (0), dynamic path builds or begins_with/get_base_dir checks on src/boss (0), resource_path identity checks on hazard (0), and scripts/*.mjs apart from the baseline (0).
- sketches/core-loop/ARCHITECTURE.md:18 (live page, missed). The src/boss row lists `hazard.gd` as a boss file: 'plus shared weak points and arena hazards (`weak_points.gd`, `hazard.gd`)'. The src/combat row at :16 lists neither file. check:docs only checks that each folder name appears, so it stays green, but the page becomes wrong.
- sketches/core-loop/tests/boss_owners_test.gd `_check_dress_and_cleanup_owners` (line 102) also runs `_src_files("res://src/boss")`. It checks has_parts, _has_parts, _free_hazards and _is_reel_impact over that list. After the move it scans 2 fewer files than before. The scope fixes only `_check_attack_owners` (line 55) and says to leave this function alone, so its claim that the scanned set stays the same is false for this function. The test does not go red (the 4 tokens appear 0 times in either moved file), but it becomes slightly looser.
- Formal model coverage pages whose covered files C13 edits. scripts/gate/model-receipts.mjs fails a receipt (`pass: clean && caught && synced`) when a covered file changed after the page's sync commit. The pages: brindlereel-coverage.md (src/boss/boss.gd), deferred-coverage.md and weaponcadence-coverage.md (src/combat/cannon_kit.gd), destructibles-coverage.md (src/world/contraptions.gd), hazard-coverage.md (src/world/events/storm_seek.gd). This is a wave-gate concern for the Gate, not a writer edit. The change is one preload line per file, so the model's meaning is unchanged.
- sketches/core-loop/DESIGN-NOTES.md:505 (note 10) repeats the 'one boss-to-combat preload' seam claim. It is a numbered design-notes record. List it as dated and leave it, but the brief should name it so the writer does not hunt for it.
- sketches/core-loop/tools/power_read.gd:86 (`_game.presentation.audio`) is a file-level overlap with S9 that the scope did not name.

**Claims in the scope that are wrong.**
- 'ARCHITECTURE.md rows 16 and 18 do not name either file, so no edit': wrong. Row 18 names `hazard.gd` under src/boss.
- 'telegraph_timing_reactor_test ... 0 warn_seconds=, WINDUP or WARN in either file': wrong in fact, right in outcome. hazard.gd:101 is `\twarn_seconds = maxf(warn_floor, warn)`, which the `\n\s*warn_seconds\s*=\s*([A-Za-z0-9_.]+)` regex matches. It captures 'maxf', `consts.get("maxf")` is null, so no row is added. hazard.gd also declares `enum { WARN, LIVE, DONE }`, so WARN (int 0) is in its constant map, but that elif branch is never reached. It is report-only either way, so nothing breaks.
- 'The set of scanned files is then the same as before the move, so no check loosens' (boss_owners_test): true only for `_check_attack_owners`. `_check_dress_and_cleanup_owners` scans the same `_src_files("res://src/boss")` list and would lose the two files.
- Rewrite command shape: the scope runs `git grep -l -z ... | xargs -0 perl -pi -e ...` as one shell line. STRUCTURE-SWEEP.md 'Checks' requires one plain command with no pipe chains, no $(...) and no variables, with anything longer put in a script file under artifacts/local/ and run by name. As written, the writer would stall on an approval prompt.
- S9 overlap list is incomplete: it also includes tools/power_read.gd:86. attack_sheet_core.gd:270 `_path("audio")` is a file read, not an audio-node lookup, so it is not an overlap.

**Overlap with the unit in flight.**
- S9 (SOUND-06, audio lookup): 6 shared files. src/boss/waking.gd (C13 changes :10, S9 likely :938), src/combat/cannon_kit.gd (C13 :8, S9 :420-422), tools/power_read.gd (C13 :7, S9 :86), tests/boss_charge_tear_test.gd (S9 :64), tests/cannon_kit_test.gd (S9 :539), tests/threat_sound_test.gd (S9 :40). The lines differ, but S9 may add a preload next to the Hazard preload in those tests, so there is a risk of a conflict on adjacent lines.
- T12 (TT-03, static resets): 2 shared files. src/boss/boss.gd (C13 :7 preload; `static var _pickup_materials` at :32) and tests/colour_cvd_test.gd (C13 :9 preload; Threat.reset_for_tests at :90 and :99). C13 does not touch tools/test_batch_driver.gd, and neither moved file has a static var.
- H3 (CORE-19, game.gd display settings): shares sketches/core-loop/ARCHITECTURE.md only if C13 edits rows 16 and 18 (H3 would edit the src/game.gd row at :11 or the src/ui row). The lines differ.
- G30 (LEAD-219, fast-check stand-ins): no shared file. C13 touches nothing in scripts/ except the baseline JSON, and nothing in tests/doubles.
- Landing order: land C13 last of the five, after S9, T12 and H3. Its rewrite is a script the writer or Gate can rerun on any tip in seconds, and landing last means no later unit brings back a load of the old path. After merging, the Gate reruns `git grep -n -P 'res://src/boss/(hazard|boss_attacks)\.gd'` and expects 0, then regenerates the L20 baseline if another unit also touched it.

**The plan the check recommends.** Keep the scope's plan. It is the least-code fix and adds no layer: git mv the 4 files and rewrite 72 path strings in 60 files. Lint was checked on a scratch copy at L20 256 -> 254 with L16 unchanged; I found no missed loader. Adjust it in five places:

(1) Put the rewrite in a script file, artifacts/local/c13-rewrite.sh, holding the git grep -l -z | xargs -0 perl line, and run it by name. That follows the command-shape rule.

(2) In boss_owners_test.gd, add one helper used by both `_check_attack_owners` (line 55) and `_check_dress_and_cleanup_owners` (line 102), so every owner check scans exactly the files it scanned before:
`func _boss_files() -> Array[String]:` / `var out := _src_files("res://src/boss")` / `out.append_array(["res://src/combat/hazard.gd", "res://src/combat/boss_attacks.gd"])` / `return out`
Leave `_check_waking_mind_boundary` on `_src_files("res://src/boss")`, since it filters to waking* files. Leave the labels saying 'in src/boss/' as they are; that is fewer edits.

(3) In CONTRACTS.md, delete the 'Seam' bullet at :498 instead of rewriting it. Line 473 already says both nodes share the grammar, and the writer rules say to delete what the change replaces. Change :473 to src/combat/hazard.gd.

(4) In ARCHITECTURE.md, edit row 18 to drop `hazard.gd` ('plus shared weak points (`weak_points.gd`)'), and add 'boss hazards (`hazard.gd`, `boss_attacks.gd`)' to the src/combat row at :16. That is the one place the folder map lives. The new rows in src/combat/README.md's Files table are optional, since that table already leaves out many combat files (relic_swaps.gd, mind_hand.gd). Skip them unless the Gate wants them.

(5) tools/attack_sheet_core.gd PATHS["hazard"] becomes the same as `_path()`'s default ('res://src/combat/%s.gd'). Rewrite it rather than delete it: PATHS already lists other combat paths explicitly (hand, wmind, mini, rec, roster).

Keep the other docs (LEGIBILITY.md:52 and :68, ATTACK-READS.md:15 and :117, GROUNDING.md:366) as the scope says: change only the path. Their line numbers were already stale (MIN_WARN is at hazard.gd:13, not :19), and the brief should say not to fix them.

mind_attacks.gd and boss_model.gd stay where they are, for the scope's reasons, which I confirmed: mind_attacks.gd loads arena.gd and boss_rules.gd.

**What the brief must carry.**
- Run the path rewrite from a script file under artifacts/local/ (for example c13-rewrite.sh, holding `git grep -l -z -P 'res://src/boss/(hazard|boss_attacks)\.gd' -- sketches/core-loop | xargs -0 perl -pi -e 's#res://src/boss/(hazard|boss_attacks)\.gd#res://src/combat/$1.gd#g'`), run by name. Do not type it as a pipe on the command line. Then `git grep -n -P 'res://src/boss/(hazard|boss_attacks)\.gd' HEAD -- sketches/core-loop` must print 0, and `git grep -c -P 'res://src/combat/(hazard|boss_attacks)\.gd'` must total 72 lines in 60 files.
- boss_owners_test.gd: add `_boss_files()` (src/boss plus the two moved combat paths, built with append_array so the result stays Array[String]) and use it at line 55 (`_check_attack_owners`) and line 102 (`_check_dress_and_cleanup_owners`). Leave line 44 (`_check_waking_mind_boundary`) on src/boss. Do not scan all of src/combat: `func _clear(` is in churn_ground.gd:94 and rivet_kit.gd:1736, and `static func _flat(` is in 6 combat files. The expected owner lists change only by the path rewrite.
- ARCHITECTURE.md: drop `hazard.gd` from the src/boss row (:18) and add `hazard.gd` and `boss_attacks.gd` to the src/combat row (:16).
- CONTRACTS.md: change :473 to `src/combat/hazard.gd` and delete the 'Seam.' bullet at :498. Leave DESIGN-NOTES.md:505, BACKLOG.md:6831 (FX-27), W13-INTEGRATION*.md, the structure-sweep survey pages, pool.tsv, docs/decisions.tsv and the TADR-014 snapshot tables as dated records. Leave the stale comment at tests/consumed_light_test.gd:56 (writer rule 5) and list it as a later comment-slice item.
- Do not change the line numbers cited in LEGIBILITY.md:68 (`hazard.gd:19`) or GROUNDING.md:366 (`hazard.gd:6`); change only the path segment.
- The '# fast-lane sources:' header in tests/boss_lead_line_brindle_ram_test.gd:3 is a tool-read line (scripts/lib/comment-lines.mjs, which `namesOf` in sketch-fast.mjs reads). The rewrite must change its path, and that is the only comment line that changes.
- After the move, run `HOME=$PWD/artifacts/local/mac-home node scripts/import-stamp.mjs import` before any Godot test, so the moved scripts are re-imported. Never copy a .godot folder.
- Gate follow-up, not a writer edit: five formal coverage pages list a file C13 edits by one preload line. They are brindlereel (boss.gd), deferred and weaponcadence (cannon_kit.gd), destructibles (contraptions.gd) and hazard (storm_seek.gd). model-receipts.mjs fails those receipts until their sync lines are refreshed at promotion.
- Expected scanner effects, none of them a red: telegraph_timing_reactor_test's report regex matches hazard.gd:101 but yields no row; flash_comfort_case, world_constants_case, combat_helper_owners_case and warden_reach_ins_case now see both files with 0 matching sites; threat_sites_test FOLDERS already holds both combat and boss.
- Done also requires: `npm run sketch:lint` passes with L20=254 and L16=112, and the baseline diff is exactly the 2 deleted lines `src/combat/cannon_kit.gd -> src/boss/hazard.gd` and `src/combat/relic_swaps.gd -> src/boss/hazard.gd`; `npm run check:docs` and `npm run check:project` pass; one plain `npm run sketch:fast -- --base origin/entropy/gate`, run with the nohup + caffeinate -w pattern.
- Unsettled (no Godot run): the runtime behaviour of append_array on the typed Array[String] (expected fine, since the items are String literals), and every focused test after the rewrite.
