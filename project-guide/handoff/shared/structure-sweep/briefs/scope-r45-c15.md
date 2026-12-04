# Scope of unit C15, round 45

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C15: combat stops loading boss scripts (COMBAT-15 and LEAD-228). First slice: move boss/mind_attacks.gd down to src/combat, which removes 4 of the 5 combat->boss L20 pairs. Leave mind_hand -> boss_model.

**Why.** What is left at tip 76d7704ab: 7 loads in 5 combat files, which make 5 L20 pairs. Six loads in 4 files target src/boss/mind_attacks.gd: cannon_kit.gd 1, combat.gd 1, relic_swaps.gd 1, ultimate.gd 3 (all inline preloads). One load targets src/boss/boss_model.gd, from mind_hand.gd. No combat file names a boss class_name (BossContract is the only one, with 0 uses in src/combat). COMBAT-15's text ('9 loads in 5 files') is stale. Combat needs these things from mind_attacks: cannon_kit calls MindAttacks.commit() (the pure function that builds descriptors) and reads LANE_HALF, PLATE_HALF_BAND, PLATE_HALF_SPAN and FAMILIES. combat.gd reads BRACE_MULT. relic_swaps reads LANE_WARN. ultimate reads FAMILIES and RUSH_HALF_BAND. The Remembered Cannon fires the Mind's own attack deck, so the deck is a shared fact, and it belongs in the lower layer (combat), beside hazard.gd and boss_attacks.gd, which C13 moved the same way. mind_attacks.gd loads only two things from boss. First, Arena.FLOOR_R, which is only ever a default argument: every src caller passes radius (mind.gd:461 passes PAD_RADIUS, cannon_kit.gd:58 passes radius), so only tests use the default. Second, Rules.CONTACT_KINDS, read as VERBS for the plate's seeded verb pick. Once those two are settled, the whole file moves with no new layer. I simulated the move on a scratch copy with node scripts/sketch-lint.mjs. Exactly 4 L20 entries become 'no longer offends': cannon_kit, combat, relic_swaps and ultimate -> boss/mind_attacks.gd. L20 goes from 254 to 250. L16 stays at 112, and no other list changes. No new L20 pair appears, because presentation -> combat and boss -> combat both point downhill. mind_hand -> boss_model is not worth fixing in this unit. boss_model.gd is half model loading (it loads presentation/bake_look.gd and ink_outline.gd) and half boss intro-card UI (CanvasLayer, Label). Moving it down to combat drags boss UI into combat and rewrites 19 files to save one entry. Moving it up to presentation adds 4 new boss->presentation L20 entries (boss.gd, mind_dress, requisition, waking_dress), which the lint refuses. A hand-in would need a static Callable or a ctx hook, because fleet.gd, the director and mind.gd all spawn the hand. And mind_hand.gd stays on the L20 list anyway through ui/icons.gd. The honest fix is splitting boss_model.gd between presentation and UI, which is separate work.

**Files it would change.**
- sketches/core-loop/src/boss/mind_attacks.gd -> sketches/core-loop/src/combat/mind_attacks.gd (git mv, with its .uid uid://4ucow5wf00v7)
- sketches/core-loop/src/combat/boss_attacks.gd
- sketches/core-loop/src/combat/cannon_kit.gd
- sketches/core-loop/src/combat/combat.gd
- sketches/core-loop/src/combat/relic_swaps.gd
- sketches/core-loop/src/combat/ultimate.gd
- sketches/core-loop/src/combat/README.md
- sketches/core-loop/src/boss/boss_rules.gd
- sketches/core-loop/src/boss/boss.gd
- sketches/core-loop/src/boss/mind.gd
- sketches/core-loop/src/boss/waking.gd
- sketches/core-loop/src/presentation/harmony.gd
- sketches/core-loop/src/presentation/quiet_gun.gd
- sketches/core-loop/tools/attack_sheet_core.gd
- sketches/core-loop/tests/arc_mark_test.gd
- sketches/core-loop/tests/boss_owners_test.gd
- sketches/core-loop/tests/boss_weak_parts_test.gd
- sketches/core-loop/tests/boss_weak_points_test.gd
- sketches/core-loop/tests/cannon_kit_test.gd
- sketches/core-loop/tests/cannon_ultimate_test.gd
- sketches/core-loop/tests/challenge_dials_test.gd
- sketches/core-loop/tests/combat_bughunt_test.gd
- sketches/core-loop/tests/highdraft_combat_test.gd
- sketches/core-loop/tests/kit_cue_level_test.gd
- sketches/core-loop/tests/mind_arena_bound_test.gd
- sketches/core-loop/tests/mind_attack_families_test.gd
- sketches/core-loop/tests/mind_escape_guarantee_test.gd
- sketches/core-loop/tests/mind_fight_test.gd
- sketches/core-loop/tests/mind_plate_reach_test.gd
- sketches/core-loop/tests/threat_sites_test.gd
- sketches/core-loop/tests/w45_cannon_relics_test.gd
- sketches/core-loop/tests/w47_h2_heroes_test.gd
- sketches/core-loop/CONTRACTS.md
- sketches/core-loop/ARCHITECTURE.md
- project-guide/handoff/shared/alpha-status/intent-check/scorecard.py
- scripts/sketch-lint.baseline.json (regenerated only)

**Searches it ran.**
- git grep -n -P 'src/boss|boss/' TIP -- sketches/core-loop/src/combat: 7 lines. cannon_kit.gd:10, combat.gd:29, mind_hand.gd:5, relic_swaps.gd:10, ultimate.gd:1048,1075,1083. Per target: mind_attacks.gd 6 loads in 4 files, boss_model.gd 1 load in 1 file.
- git grep -n -P '^class_name' TIP -- sketches/core-loop/src/boss: 1 hit (BossContract). git grep -c -w BossContract TIP -- src/combat: 0.
- Baseline (node over scripts/sketch-lint.baseline.json): the L20 list has 254 entries, 5 of them combat->boss (the 4 mind_attacks pairs plus mind_hand -> boss_model). L16 has 112 keys. boss/mind_attacks.gd is not on L16. mind_hand.gd also has L14 entries _rim_masks and _warned_models, plus an L20 entry -> ui/icons.gd.
- scripts/sketch-lint.mjs: no boss-isolation rule exists. COMBAT-15's proposed 'combat -> boss ban' is already enforced by L20 (TADR-014: layer 4 combat < layer 5 boss).
- git grep -l -P 'boss/mind_attacks\.gd' TIP -- sketches/core-loop: 27 files. git grep -c -F 'res://src/boss/mind_attacks.gd': 31 lines in 26 files. Across the whole repo, 'src/boss/mind_attacks.gd' appears 42 times in 31 files; the extra hits are frozen surveys, GROUNDING.md (frozen), pool.tsv, the baseline, scorecard.py and design-v3/pilots/cannon.md (dated spec).
- git grep -n -P '(MindAttacks|...)\.(commit|commit_any|commit_safe|lane|split_lane|rush|plate|away_lane)\(': every src caller passes radius (mind.gd:461, cannon_kit.gd:58). Tests that rely on the Arena.FLOOR_R default: challenge_dials_test.gd:383, mind_attack_families_test.gd:46 and :50, mind_plate_reach_test.gd:67 and :68.
- git grep -c -P '\bRules\.CONTACT_KINDS\b': boss.gd 4, mind.gd 3, mind_attacks.gd 1, waking.gd 1, tests/mind_plate_reach_test.gd 1. tools: 0. md: 0. Other copies of the list: combat.gd:67 (same order stomp, ram, slam), warden.gd:34 (stomp, slam), juice.gd:38 and player_fx.gd:62 (different orders).
- Loaders of combat/boss_attacks.gd in src: mind.gd, mind_attacks.gd, waking_attacks.gd, hazard.gd. Not loaded by boss.gd or waking.gd. Neither stub_boss.gd nor any parent declares BossAttacks or CONTACT_KINDS, so adding the const clashes with nothing.
- Loaders of boss/boss_model.gd: 19 files. 7 src (boss.gd, mind_dress, requisition, waking_dress, combat/mind_hand, presentation/flourish_cues), plus tests, tools/test_batch_driver.gd, tools/kinetic_sheet_capture.gd and CONTRACTS.md. boss_model.gd defines load_scene, colour_view, player_of, hide_primitive, own_clips, loop_clip, blend_for, play, plus card_layer, card_panel, card_label, is_card_dismiss, dismiss_card, step_card and hide_warden_body.
- Scratch lint simulation (mv plus sed on a git-archive copy): 'sketch-lint fail: 5 findings' = the L18 no-git artefact plus 4 BASELINE 'no longer offends' L20 lines. L16 stays at 112. The CONTACT_KINDS move to boss_attacks was simulated too and adds no finding.
- Unit cases matching 'boss' (git grep -c over tests/unit/*case.gd): 15 files. None pins combat->boss loads. Tests named *isolation*: boss_clip_isolation_test (resource isolation of imported clips; loads MindHand and BossModel; untouched), panels_isolation_test and seed_isolation_test (unrelated).
- Folder-scan tests that see the move: boss_owners_test (scans src/boss and appends the combat files C13 moved), threat_sites_test (FOLDERS combat plus boss; key dict at :84 pins the path), telegraph_timing_reactor_test._pack_warns (combat DirAccess, report only, not gated), and combat_helper_owners_case, world_constants_case and flash_comfort_case (patterns that mind_attacks.gd does not match).
- Formal pages (git grep over .agents/skills/scrapkeep-verify-formal): DeferredEffects.tla models combat.gd's _exposed rows and cannon marks. WeaponCadence.tla models cannon_kit paint, lane and interrupt. BrindleReel covers boss.gd. None models BRACE_MULT, LANE_* or CONTACT_KINDS: the move changes no modelled state.
- git fetch; origin/entropy/t14-test-gaps is at 9fa200a2e (12 files: stand-ins-receipt.mjs, sketch-lint.baseline.json L14, lamp_swarm.gd, dig_combat_test, 5 helper tests, prim_census_test, display_owner_case, tools/test_batch_driver.gd). origin/entropy/v6-public-calls-not-private-names is not pushed.

**Parts.**
- **1. Move the Mind's attack deck down to combat (one commit).** git mv sketches/core-loop/src/boss/mind_attacks.gd and mind_attacks.gd.uid to src/combat/. Keep the uid value, the file name and the const name MindAttacks. In the moved file, delete `const Arena := preload("res://src/boss/arena.gd")` and `const Rules := preload("res://src/boss/boss_rules.gd")`. Turn `radius := Arena.FLOOR_R` into a required `radius: float` in all 8 signatures: commit_any, commit, commit_safe, away_lane, lane, split_lane, rush and plate. Keep the defaults after it (removed := [], warn_scale := 1.0). Move the contact-kind fact down with no copy left behind: add `const CONTACT_KINDS := ["stomp", "ram", "slam"]` to src/combat/boss_attacks.gd (the leaf 'what the boss attack decks share'), delete that line from src/boss/boss_rules.gd:32, and set mind_attacks `const VERBS := BossAttacks.CONTACT_KINDS`. The order must stay stomp, ram, slam, because plate() seeds the verb pick by index. Switch the 9 readers to BossAttacks.CONTACT_KINDS: boss.gd 1431, 1661, 1716 and 1782; mind.gd 374, 430 and 519; waking.gd 828; tests/mind_plate_reach_test.gd:116. Add `const BossAttacks := preload("res://src/combat/boss_attacks.gd")` to boss.gd and waking.gd (mind.gd already has it). Rewrite every 'res://src/boss/mind_attacks.gd' string to the combat path, 31 lines in 26 files. The src files are cannon_kit.gd, combat.gd, relic_swaps.gd, ultimate.gd (3 inline preloads: swap the path in place), boss/mind.gd, presentation/harmony.gd:111 and presentation/quiet_gun.gd:5. Then tools/attack_sheet_core.gd:9 and the 18 tests. Tests that used the default radius pass Arena.FLOOR_R explicitly, which is the same value: challenge_dials_test.gd:383, mind_attack_families_test.gd:46 and :50 (Arena is already preloaded), and mind_plate_reach_test.gd:67 and :68 (add an Arena preload; also add BossAttacks for :116). challenge_dials_test also needs an Arena preload. In boss_owners_test, _boss_files() appends 'res://src/combat/mind_attacks.gd' next to hazard and boss_attacks, so the owner checks scan the same files as before. The forbidden list in _check_waking_mind_boundary (:45), attack_files (:64) and the _flat list (:81) get the combat path. Otherwise the waking guard would silently look for a path no file holds. threat_sites_test.gd:84 gets the key renamed (same expected value). In project-guide/handoff/shared/alpha-status/intent-check/scorecard.py:233, the Mind's file list gets the combat path, because lines_of() skips a missing path silently and the Mind's fight_code_lines would drop. Live pages: CONTRACTS.md:815 says mind_attacks.gd now lives in src/combat; ARCHITECTURE.md:16 adds `mind_attacks.gd` to the combat row next to hazard.gd and boss_attacks.gd; src/combat/README.md gets one Files row ('the Mind's attack deck the Remembered Cannon also fires: the four families, their warns, live times and widths, the plate's brace and verb'). Do not edit design-v3/pilots/cannon.md (a dated spec), docs/art/reference/GROUNDING.md (frozen), the survey pages or pool.tsv. Regenerate the baseline: exactly 4 L20 lines go.
- **2. mind_hand.gd -> boss/boss_model.gd.** Leave it, and say why in the pull request. It is a model loader and clip helper (load_scene, player_of, hide_primitive, own_clips, loop_clip, blend_for, play) in a boss file that also holds the boss intro card UI. Moving it down drags UI into combat for -1 entry. Moving it up adds 4 boss->presentation L20 entries. A hand-in adds static state. mind_hand.gd stays on L20 through ui/icons.gd anyway. Record it as a new lead: split boss_model.gd so its model and clip half and its card half each go to their own layer.

**Left, with reasons.**
- mind_hand.gd -> boss/boss_model.gd (reason in part 2). After C15 it is the only combat->boss L20 entry.
- The Mind's anthem members (ANTHEM_*, anthem_phase, anthem_bpm_delta, anthem_phase_name, finale_lift_semitones, phase_cap, FALLBACK_PATHS, commit_safe) move with the file instead of being split into mind.gd. They are keyed to the deck's phase count (phase_cap = FAMILIES.size()), and splitting them adds churn in mind.gd (on L16) and highdraft_combat_test for no lint gain. Splitting them out is a possible later lead.
- The combat.gd:67 CONTACT_KINDS copy, and the warden, juice and player_fx lists with other orders. Folding combat.gd's copy into boss_attacks would change grapple_mutations' combat.CONTACT_KINDS and ui/first_steps' spawner.CONTACT_KINDS reaches, which is outside this unit. Record it as a lead.
- COMBAT-15's 'add a combat -> boss ban to sketch-lint': L20 already enforces it, so add no rule.
- design-v3/pilots/cannon.md (14 mentions; dated spec), docs/art/reference/GROUNDING.md (frozen), and the survey pages combat.md, boss-movement-build.md and visuals-fx.md (frozen). These keep the old path.

**Done looks like.** The file is at src/combat/mind_attacks.gd. git grep -n -F 'res://src/boss/mind_attacks.gd' -- sketches/core-loop prints nothing. git grep -n -P 'res://src/boss/' -- sketches/core-loop/src/combat prints only mind_hand.gd:5. mind_attacks.gd loads only combat/boss_attacks.gd and combat/threat_grammar.gd. git grep -n -P 'Rules\.CONTACT_KINDS|const CONTACT_KINDS' -- sketches/core-loop/src/boss prints nothing. Against the base, the baseline diff removes exactly the 4 L20 lines (cannon_kit, combat, relic_swaps, ultimate -> boss/mind_attacks.gd), so L20 is 250, L16 stays 112, and no list grows. boss_owners_test scans the moved file. threat_sites_test pins the same types under the new key. No test's expected value changes. No comment is added. Nothing a player sees or hears changes: same constants, same seeded verb order, and the same radius at every src caller. sketch:fast --base, sketch:lint, npm test, lint:js and check:docs all pass.

**Focused tests.**
- tests/boss_owners_test.gd
- tests/threat_sites_test.gd
- tests/mind_attack_families_test.gd
- tests/mind_plate_reach_test.gd
- tests/challenge_dials_test.gd
- tests/mind_arena_bound_test.gd
- tests/mind_escape_guarantee_test.gd
- tests/mind_fight_test.gd
- tests/cannon_kit_test.gd
- tests/cannon_ultimate_test.gd
- tests/w45_cannon_relics_test.gd
- tests/w47_h2_heroes_test.gd
- tests/arc_mark_test.gd
- tests/kit_cue_level_test.gd
- tests/highdraft_combat_test.gd
- tests/combat_bughunt_test.gd
- tests/boss_weak_points_test.gd
- tests/boss_weak_parts_test.gd
- tests/attack_sheet_test.gd
- tests/unit_suite_test.gd
- tests/waking_fight_test.gd
- tests/boss_posture_test.gd
- tests/warden_mind_brace_test.gd
- node scripts/sketch-lint.test.mjs (via npm test)

**Risks.**
- Changed files shared with in-flight V6 (not pushed yet): src/boss/boss.gd and src/boss/waking.gd. V6 adds fight_phases() and floor_bodies() far from the Rules preload and the CONTACT_KINDS reads. V6 also owns src/presentation, and C15 edits harmony.gd:111 and quiet_gun.gd:5, which V6's brief does not name. Land C15 after V6.
- Changed files shared with T14 (pushed, 9fa200a2e): only scripts/sketch-lint.baseline.json (T14 removes the L14 lamp_swarm entry; C15 removes 4 L20 entries). Regenerate it after merging; land C15 after T14. T14's tools/test_batch_driver.gd and test files are not touched by C15.
- Other candidates. W9 (world map_gorge, map_dig, world.gd, map_probe_floors): no shared file. B10 (tools/bot_driver.gd): no shared file; bot_driver loads boss_rules but reads no CONTACT_KINDS. S10: probably no shared file. tools/attack_sheet_core.gd turned up in an 'audio' grep, but it only holds a source path key and reads audio.gd's text, not a ctx audio lookup. If S10 claims it, the edits are on different lines and either can land first. G33 (sketch-fast.mjs, hooks, maybe sketch-lint.mjs movedBySplit for LEAD-263, TADR-014): no shared file except possibly the regenerated baseline. C15 creates no renamed or split entries, so movedBySplit does not matter; either order works.
- Making radius required changes what a caller must provide. A hidden caller that relies on the default would break at parse or run time. The searches found only the 5 test call sites, but the writer must rerun the search, including call() and callv() strings, before the change.
- boss.gd is covered by the BrindleReel formal model, and combat.gd's _exposed and cannon_kit by DeferredEffects and WeaponCadence. Say in the pull request that only the source of constants changes and no modelled state does.
- Adding BossAttacks to boss.gd and waking.gd puts no new file on L16. The simulation shows L16 stays at 112, but the writer must confirm this on the merged head.

**Not settled.**
- The brief's premise that src/combat/README.md 'names mind_hand.gd -> boss/boss_model.gd and cannon_kit.gd -> boss/mind_attacks.gd' does not hold at the tip. D6's commit 87b44eba1 deleted the false sentence instead of listing those exceptions, so the README names no combat->boss load. C15 only adds a Files row.
- Where CONTACT_KINDS should live: boss_attacks.gd (recommended; already loaded by mind.gd, mind_attacks.gd and hazard.gd) versus a core file. core/boss_posture.gd's BASE keys run in a different order (ram, stomp, slam), so they cannot stand in for the list. The fallback of a literal VERBS in mind_attacks touches V6's files less, but it leaves a third copy of the fact, so I rejected it.
- I did not run Godot. The required-argument signatures and the new preloads are settled by reading only. sketch:fast on the writer's branch is the proof.
- Whether pool row LEAD-228 (status 'landed', C13) should be reopened or COMBAT-15 alone should carry C15 is for the coordinator. COMBAT-15's 'Left' text overstates the loads (9 in 5 files); the tip has 7 loads in 5 files, which is 5 L20 pairs.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- sketches/core-loop/tests/mind_attack_families_test.gd:9 holds a comment that names the old path: '# The Mind's attack families (src/boss/mind_attacks.gd) over 200 seeded commits across' (the sentence runs to line 13, and line 14 is a bare '#'). The scope's sweep covers only 'res://src/boss/mind_attacks.gd' strings, so this comment is missed, and the scope's done-grep (-F 'res://src/boss/mind_attacks.gd') would not catch it. The writer rules say that when a rename reaches a name inside an old comment, the writer deletes the comment rather than editing it. Nothing breaks if it is left; it would just go stale.
- sketches/core-loop/tests/mind_plate_reach_test.gd:7 `const Rules := preload("res://src/boss/boss_rules.gd")`. Its only use is line 116 (git grep -n -w Rules printed lines 7 and 116 only). Once line 116 reads BossAttacks.CONTACT_KINDS, the Rules preload is dead. The scope says to add a BossAttacks preload but does not say to delete Rules. Replace the Rules line with the BossAttacks line; do not keep both.
- sketches/core-loop/tools/attack_sheet_core.gd:171 `_short(path)` returns path.trim_prefix('res://src/'), so the attack sheet's source labels change from 'boss/mind_attacks.gd:LANE_WARN' (and so on) to 'combat/mind_attacks.gd:...'. The output goes only to artifacts/local/challenge/attack-sheet (tools/attack_sheet.gd:8), nothing committed holds those labels (git grep 'mind_attacks' over the whole repo: 37 files, none of them a sheet output), and tests/attack_sheet_test.gd pins no path. So nothing breaks. It is a dev-tool output change the pull request should name.

**Claims in the scope that are wrong.**
- Only minor. The scope names boss.gd as the BrindleReel-covered file, but .agents/skills/scrapkeep-verify-formal/references/brindlereel-coverage.md and BrindleReel.tla:3 also cover src/boss/boss_rules.gd, which C15 edits by deleting CONTACT_KINDS. Neither page models contact kinds (git grep -i 'contact|stomp|verb|scooter' over the formal folder hits only DeferredEffects' ContactRead, which is about combat.gd's _exposed rows, and a scooter comment in BrindleReel). So the conclusion holds, but the pull request must name boss_rules.gd too.
- The scope's done check `git grep -n -F 'res://src/boss/mind_attacks.gd' -- sketches/core-loop prints nothing` is too narrow: it passes while the test comment above still names src/boss/mind_attacks.gd. Use `git grep -n -F 'boss/mind_attacks' -- sketches/core-loop project-guide/handoff/shared/alpha-status`. It should print nothing; the frozen and dated pages are outside that path set except the scorecard, which is fixed.

**Overlap with the unit in flight.**
- V6 (not pushed; brief r44-v6.md): shared files src/boss/boss.gd and src/boss/waking.gd. V6 adds Boss.fight_phases() and Waking.floor_bodies(). C15 adds one `const BossAttacks := preload("res://src/combat/boss_attacks.gd")` line after `const Rules` at the top of each file (boss.gd:3, waking.gd:5), and switches the Rules.CONTACT_KINDS reads at boss.gd 1431, 1661, 1716 and 1782 and at waking.gd 828. These are different regions, so a text conflict is unlikely, but land C15 after V6. V6's scope names neither harmony.gd nor quiet_gun.gd, and it does not edit boss_weak_parts_test or boss_weak_points_test (they are only on its focused list), so C15's one-line path edits there do not collide. src/combat/README.md is listed in V6's brief as owned by the citations unit D6, which has already landed at the tip, so it is free.
- T14 (pushed, origin/entropy/t14-test-gaps at 9fa200a2e, 12 files): the only shared file is scripts/sketch-lint.baseline.json (T14 removes one L14 lamp_swarm line; C15 removes 4 L20 lines). After merging, regenerate the baseline with --write-baseline and never hand-merge it. Land C15 after T14.
- Round-44 candidates: there is no shared source file with W9 (map_gorge, map_dig, world.gd, map_probe_floors, stage_map), B10 (tools/bot_driver.gd, which reads no CONTACT_KINDS and no mind_attacks), S10 (tools audio lookups plus stake_devices, highdraft_scenery and world_fx; attack_sheet_core.gd only reads audio.gd's text by path and has no audio lookup), or G33 (sketch-fast.mjs, affected.mjs, hooks, sketch-lint.mjs movedBySplit). sketch-fast.mjs and affected.mjs hold no src/boss, src/combat or mind path rule, so G33 changes nothing C15 relies on. Either order works with those four. Only the regenerated baseline can conflict, and regeneration resolves it.

**The plan the check recommends.** The scope's plan stands as the least code with no layer added. I re-ran its lint simulation on a git-archive scratch copy, doing the git mv and the uid move, rewriting 31 res paths in 26 files, deleting the Arena and Rules preloads, making radius required, moving CONTACT_KINDS to boss_attacks, switching the 9 readers and adding the BossAttacks preloads to boss.gd and waking.gd. `node scripts/sketch-lint.mjs --sketch core-loop` printed exactly 4 'no longer offends' L20 lines (cannon_kit, combat, relic_swaps and ultimate -> boss/mind_attacks.gd), with L16=112, L20=254 to 250, and no other list changed. I weighed the alternatives:
(a) a literal `const VERBS := ["stomp","ram","slam"]` in mind_attacks. It is a 2-line change, but it adds a third copy of the fact. Rejected, as the scope did.
(b) mind_attacks reading combat.gd's CONTACT_KINDS. That makes a preload cycle (combat.gd preloads MindAttacks) and risks L16. Rejected.
(c) core/boss_posture.gd BASE. Its keys are in a different order (ram, stomp, slam), and plate() seeds the verb pick by index. Rejected.
Two small trims: (1) in mind_plate_reach_test, swap the Rules preload for BossAttacks rather than adding a line; (2) delete the stale comment block in mind_attack_families_test.gd (lines 9 to 14) rather than leaving it. For challenge_dials_test:383, adding an Arena preload keeps the radius value the same (44). The test checks only weak_window, so passing the existing RADIUS (36) or mod.PAD_RADIUS would add no preload, but it changes an argument value. Keep Arena.FLOOR_R so that no test's input changes. Leave mind_hand -> boss_model for the scope's reasons, which I verified: it is on L20 through ui/icons.gd too (baseline lines 579 and 580), and 19 files load boss_model.gd.

**What the brief must carry.**
- Delete the comment at tests/mind_attack_families_test.gd lines 9 to 14 (the sentence that names src/boss/mind_attacks.gd, through the bare '#' line), and say so in the pull request. Do not edit the comment to the new path (writer rule: a rename that reaches a name in a comment deletes the comment). Keep the 'Evidence limit' paragraph, which names no path.
- In tests/mind_plate_reach_test.gd, replace line 7 `const Rules := preload("res://src/boss/boss_rules.gd")` with `const BossAttacks := preload("res://src/combat/boss_attacks.gd")`, because Rules is used only at line 116. Add `const Arena := preload("res://src/boss/arena.gd")` for lines 67 and 68.
- Done-grep: `git grep -n -F 'boss/mind_attacks' -- sketches/core-loop project-guide/handoff/shared/alpha-status` prints nothing, which is wider than the res:// form. `git grep -n -w CONTACT_KINDS -- sketches/core-loop/src/boss` prints only the BossAttacks.CONTACT_KINDS reads in boss.gd (4), mind.gd (3) and waking.gd (1).
- Put `const CONTACT_KINDS := ["stomp", "ram", "slam"]` with boss_attacks.gd's other consts at the top of the file (lines 5 to 9), not appended at the end, and keep the order stomp, ram, slam.
- In the pull request, name every formally covered file touched: boss.gd and boss_rules.gd (BrindleReel), combat.gd (DeferredEffects) and cannon_kit.gd (WeaponCadence). Only where a constant is defined changes, and no modelled state does.
- In the pull request, say that the attack sheet's source labels (tools/attack_sheet_core.gd _short) now read 'combat/mind_attacks.gd:...' in its artifacts/local output. Nothing committed pins them.
- Before making radius required, rerun the caller search, including indirect forms: `git grep -n -P '(MindAttacks|mind_attacks\.gd"\))\.(commit_any|commit|commit_safe|away_lane|lane|split_lane|rush|plate)\(' -- sketches/core-loop`. At the tip it finds 19 calls. Only challenge_dials_test:383, mind_attack_families_test:46 and :50, and mind_plate_reach_test:67 and :68 omit radius. No call(), callv() or has_method() string names these functions (git grep for the quoted names finds only family-name data).
- Land after V6 and T14. Merge origin/entropy/gate, then regenerate scripts/sketch-lint.baseline.json with --write-baseline, and confirm against the gate tip that the diff removes exactly the 4 cannon_kit, combat, relic_swaps and ultimate -> boss/mind_attacks.gd L20 lines and adds none.
- Focused tests: keep the scope's list. tests/attack_sheet_test.gd is already on it and covers the PATHS 'ma' entry.
