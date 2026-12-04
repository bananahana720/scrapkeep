# Scope of unit K7, round 54

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** K7: one home for the contact kinds (LEAD-319), delete the special-cue tell branches that can never run (LEAD-323), fix one README phrase (LEAD-315). Base 42dcc1af350db8caa7361db73a0b8401c8c8d4d7.

**Why.** All three findings hold at the tip.

LEAD-319: combat.gd:67 declares `const CONTACT_KINDS := ["stomp", "ram", "slam"]`, the same list as boss_attacks.gd:10. juice.gd:38 holds `["ram","stomp","slam"]` and player_fx.gd:62 holds `["ram","slam","stomp"]`. The reordered copies are the same fact. Every use of them is a membership test: juice.gd:431 `not kind in`, player_fx.gd:450 `kind in`. The one loop over one of them is tests/unit/impact_table_case.gd:32, which appends the kinds to a list that is only checked with has() and with all() at :45. So the order changes nothing, and the three copies should have one home. Because of that copy, other code reaches the list through an object: grapple_mutations.gd:521 and :600 read `combat.CONTACT_KINDS`, and first_steps.gd:139 reads `spawner.CONTACT_KINDS`. The boss stand-in mirrors the constant (boss_spawner_double.gd:3), and test_tool_owners_test.gd:63 only checks that the mirror matches.

LEAD-323: Dispatcher, Foreman (2 sites), Linker and Splitter each check `ResourceLoader.exists(<special_cues path>)` and otherwise emit `special_tell.emit("tell")`. special_cues.gd is tracked, and combat.gd:46, audio.gd:44 and machine_fx.gd:9 already preload it, so the fallback can never run. It also breaks the rule in CONTRACTS.md, section "Special cues": "A behaviour calls `SpecialCues.tell(self)` ... and does not emit `special_tell("tell")` itself". Dispatcher also carries two statics and a getter just to cache the load, and both statics are on the L14 baseline (lines 63-64). In tests/dig_combat_test.gd, the comment at :363 and the label at :366 describe a merged mast cache that B13 deleted (merge d053570bc).

LEAD-315: micro_mutations.gd keeps counts only for the synergies (`_cross_counts` and `cross_synergy_count`), so README line 15's "with their counts" is wrong.

The whole change is small edits in about 16 files, which fits one writer in one session.

**Files it would change.**
- sketches/core-loop/src/combat/combat.gd
- sketches/core-loop/src/combat/grapple_mutations.gd
- sketches/core-loop/src/presentation/juice.gd
- sketches/core-loop/src/presentation/player_fx.gd
- sketches/core-loop/src/ui/first_steps.gd
- sketches/core-loop/tests/doubles/boss_spawner_double.gd
- sketches/core-loop/tests/test_tool_owners_test.gd
- sketches/core-loop/tests/unit/impact_table_case.gd
- sketches/core-loop/src/combat/dispatcher.gd
- sketches/core-loop/src/combat/foreman.gd
- sketches/core-loop/src/combat/linker.gd
- sketches/core-loop/src/combat/splitter.gd
- sketches/core-loop/tests/dig_combat_test.gd
- sketches/core-loop/src/combat/README.md
- sketches/core-loop/tests/unit/combat_helper_owners_case.gd
- scripts/sketch-lint.baseline.json (regenerated with the tool only)

**Searches it ran.**
- git grep -n -P 'CONTACT_KINDS' TIP -- sketches scripts → 37 lines. Six declarations: boss_attacks.gd:10 [stomp,ram,slam]; combat.gd:67 (the same list); juice.gd:38 [ram,stomp,slam]; player_fx.gd:62 [ram,slam,stomp]; warden.gd:34 [stomp,slam] (a subset); boss_spawner_double.gd:3 (`:= Combat.CONTACT_KINDS`). Readers of combat's copy: combat.gd 7 own uses (624, 666, 889, 902, 1102, 1177, 1248), grapple_mutations.gd 2 (521, 600, as `combat.CONTACT_KINDS`), first_steps.gd 1 (139, as `spawner.CONTACT_KINDS`), boss_spawner_double.gd 1 (57), test_tool_owners_test.gd 1 (63). Readers of the presentation copies: juice.gd:431, player_fx.gd:450, impact_table_case.gd:32 and :45. Already on BossAttacks: boss.gd 4, mind.gd 3, waking.gd 1, mind_attacks.gd:12 (`VERBS :=` alias), mind_plate_reach_test.gd 1.
- git grep -n -P '"CONTACT_KINDS"|CONTACT_KINDS"' → 1 hit, a test label only, so nothing reads the constant by string name.
- git grep -n -P '\[\s*"(stomp|ram|slam)"\s*,\s*"(stomp|ram|slam)"\s*,\s*"(stomp|ram|slam)"\s*\]' TIP -- src tests tools → 25 lines. In src: hotwire_rules.gd:12 ELIGIBLE (build layer), redline.gd:20 SPEND_KINDS, companion.gd:220 (core layer), audio.gd:3889, and inline lists at chaser.gd:404, combat.gd:678, dunk.gd:43, line_cutter.gd:276, prop_crew.gd:238 and ultimate.gd:262. Plus 11 in tests.
- git show TIP:scripts/sketch-lint.mjs → LAYERS = core,movement,build,combat,boss,world,presentation,ui,... So combat, presentation and ui may load src/combat/boss_attacks.gd. boss_attacks.gd preloads only movement/tuning.gd, which preloads nothing, so no new edge can create a loop (L16).
- git grep -n -P 'special_cues|SpecialCues|special_tell' TIP -- src tools → the lazy pattern is in dispatcher.gd (5 SPECIAL_CUES; 77-78 statics; 91 warm call; 117-122 getter; 340-344 _voice), foreman.gd (3; 318-321 and 464-467), linker.gd (7; 236-239) and splitter.gd (3; 73-76). That makes 5 `special_tell.emit("tell")` fallbacks. linker.gd:176 emits "cut" itself, which the contract allows.
- git grep -n -P '_special_cues|_get_special_cues|\.SPECIAL_CUES|(Foreman|Linker|Splitter|Dispatcher)\.CUES|special_cues\.gd' TIP -- tests tools scripts → no test reaches the lazy members. Only sketch-lint.baseline.json:63-64 lists them (L14).
- git grep -n -P 'emit\(\\?"tell|tell\(self\)|ResourceLoader\.exists\((SPECIAL_)?CUES' TIP -- tests tools src/presentation scripts → no source scan pins the tell call shape. Tests emit the signal directly in audio_cue_clip_pin_test.gd:208, machine_fx_test.gd:101 and special_audio_test.gd:101, and tools/machine_fx_capture.gd:100 does the same; none of this changes.
- git grep -n -P -i 'mast|merged|cache' TIP -- tests/dig_combat_test.gd → 360 (a label about tile-drain caches, which is true), 363 (stale comment) and 366 (stale label). 'merged cached mast' appears nowhere else.
- git grep -n -P 'with their counts' TIP -- src/combat/README.md → 1 hit, line 15. dated-records.json does not list src/combat/README.md.
- git grep -n -P '(foreman|linker|splitter|dispatcher)\.gd' tests tools scripts → anim_tell_fit_test.gd:49 and 218-220 cite dispatcher.gd:53, foreman.gd:33 and splitter.gd:52. Those lines are already wrong (HORN_LEAD is at 19, WARN at 29, POP_DELAY at 25), and T22's LEAD-321 owns that file. world_reach_ins_case.gd pins string-reach counts (dispatcher 2, foreman 1, combat 1, grapple_mutations 1); none of the deleted lines is a string reach, so the counts stay.
- git grep -n -P 'CONTACT_KINDS|_get_special_cues|_special_cues|SPECIAL_CUES|special_cues' TIP -- '*.md' '*.json' '*.tsv' → no stage page or code_citations_case citation names a deleted symbol. CONTRACTS.md:255-257 states the rule the fallbacks break.

**Parts.**
- **1. Contact kinds: one home in BossAttacks (LEAD-319).** combat.gd: add `const BossAttacks := preload("res://src/combat/boss_attacks.gd")` to the preload block, delete `const CONTACT_KINDS` at :67, and point the 7 own uses (624, 666, 889, 902, 1102, 1177, 1248) at BossAttacks.CONTACT_KINDS. Also change the inline literal at :678 (`kind in ["stomp", "ram", "slam"]`, the same fact in the same file). grapple_mutations.gd: add the preload and change :521 and :600 from `combat.CONTACT_KINDS` to `BossAttacks.CONTACT_KINDS`. first_steps.gd: add the preload and change :139 `not kind in spawner.CONTACT_KINDS` to `not kind in BossAttacks.CONTACT_KINDS`, which drops a duck-typed read off the spawner instance. juice.gd: delete `const CONTACT_KINDS` (:38), add the preload, and use it at :431. player_fx.gd: delete `const CONTACT_KINDS` (:62), add the preload, and use it at :450; LAUNCH_KINDS stays, since it is a different fact. boss_spawner_double.gd: delete `const CONTACT_KINDS := Combat.CONTACT_KINDS` (:3), add the BossAttacks preload, and use it at :57. impact_table_case.gd: replace the `Juice` preload with `BossAttacks` and change :32 and :45. Rejected alternative: keep `const CONTACT_KINDS := BossAttacks.CONTACT_KINDS` in combat.gd. That is a one-line diff, but it keeps two names for one fact, the reaches through the combat and spawner instances, the stand-in's mirror and the equality test.
- **2. Guards for part 1.** test_tool_owners_test.gd: delete the :63 equality check (both sides no longer exist) and add "const CONTACT_KINDS" to the token list in _check_spawner_double_owners (lines 50-56). Both doubles must then not declare it, which is stronger than the old match check. combat_helper_owners_case.gd: add one t.eq in the file's existing 'has one owner' style: SourceScan.matching(t, ["res://src"], DECL + a pattern for a const whose value is a three-element list of "stomp"/"ram"/"slam" in any order). After the change it returns exactly [build/hotwire_rules.gd, combat/boss_attacks.gd, combat/redline.gd]; pin that list as a ratchet that a follow-up lowers. The simpler name-based alternative is DECL + 'const\\s+CONTACT_KINDS\\b' → [boss_attacks.gd, warden.gd].
- **3. Special cues: delete the fallbacks that can never run (LEAD-323).** dispatcher.gd: replace `const SPECIAL_CUES := "res://src/combat/special_cues.gd"` at line 5, in place, with `const SpecialCues := preload("res://src/combat/special_cues.gd")`. Delete the statics `_special_cues` and `_special_cues_checked` (77-78), the `_get_special_cues()` call in warm_shared (91) and the getter (117-122). _voice (340-344) becomes `SpecialCues.tell(self)`. foreman.gd: replace line 3 in place with the same preload; at 318-321 and 464-467 the if/else becomes `SpecialCues.tell(self)`. linker.gd: replace line 7 (`const CUES`) in place; 236-239 becomes `SpecialCues.tell(self)`. splitter.gd: replace line 3 (`const CUES`) in place; 73-76 becomes `SpecialCues.tell(self)`. Keep every `signal special_tell` declaration: attach() checks has_signal, listeners connect to it, and linker emits "cut". Leave linker's `ResourceLoader.exists(MODEL)`, which checks an optional asset. Behaviour is unchanged: the `if` branch always ran, and load() and preload return the same cached script. Guard: in combat_helper_owners_case.gd, `t.eq(..., SourceScan.matching(t, ["res://src"], 'special_tell\\.emit\\("tell"\\)'), [])`, which encodes the CONTRACTS rule. special_cues.gd emits through emit_signal, so the guard does not match it.
- **4. tests/dig_combat_test.gd (LEAD-323).** Delete the stale comment at :363. Do not reword it: the rules allow no explanatory comments. Rename the :366 label to what the check still tests, for example "Sinkhole/pit Dispatcher's mast holds at most 4 children". The check expression and its detail string stay as they are.
- **5. src/combat/README.md (LEAD-315).** Line 15: change "with their counts" to "with the synergies' counts". Run npm run check:docs and check:project.
- **6. Lint baseline.** Regenerate scripts/sketch-lint.baseline.json with the tool. L14 should lose the two dispatcher.gd keys (_special_cues and _special_cues_checked); no other change is expected.

**Left, with reasons.**
- warden.gd:34 `const CONTACT_KINDS := ["stomp", "slam"]`: a different fact, the kinds that reach the open family point, with ram left out on purpose, and used only at warden.gd:302. It shares a name with the three-kind list; a rename is a possible later item and is outside this unit.
- mind_attacks.gd:12 `const VERBS := BossAttacks.CONTACT_KINDS`: C15 set this alias just now for the Mind deck's verbs. It already reads the one home.
- redline.gd:20 SPEND_KINDS, hotwire_rules.gd:12 ELIGIBLE, companion.gd:220 and the inline literals at chaser.gd:404, dunk.gd:43, line_cutter.gd:276, prop_crew.gd:238, ultimate.gd:262 and audio.gd:3889, plus 11 test literals. Each list needs its own same-fact-or-not decision; destructibles_combat_test.gd:286 pins Redline.SPEND_KINDS as its own fact. companion.gd (core) and hotwire_rules.gd (build) sit below combat, so they cannot load BossAttacks. A whole-tree home would sit at movement level: player_ball.gd:31-33 already declares STOMP, RAM and SLAM. Propose this to the coordinator as a new lead, not part of K7.
- anim_tell_fit_test.gd line-number labels: T22 owns that file (LEAD-321). Replacing the cue consts in place keeps every cited constant's line unchanged in K7.
- CONTRACTS.md: it already states the rule K7 enforces, and C17 edits that file.

**Done looks like.** The tip has these results after the change. `git grep -n -P 'CONTACT_KINDS'` shows declarations only in boss_attacks.gd and warden.gd, and no `combat.CONTACT_KINDS`, `spawner.CONTACT_KINDS`, `Combat.CONTACT_KINDS` or `Juice.CONTACT_KINDS` anywhere. `git grep -n -P 'special_tell\.emit\("tell"\)' -- src` is empty. `git grep -n -P 'ResourceLoader\.exists\((SPECIAL_)?CUES|_get_special_cues|_special_cues'` is empty, and so is `git grep 'merged cached mast'`. README line 15 reads "with the synergies' counts". The new guards in combat_helper_owners_case.gd and the token added in test_tool_owners_test.gd pass. The L14 baseline is two keys shorter, regenerated with the tool. One plain `npm run sketch:fast -- --base origin/entropy/gate`, `npm run sketch:lint`, `npm run check:docs` and `npm run check:project` are green. No test's expected value changed.

**Focused tests.**
- tests/test_tool_owners_test.gd
- tests/unit_suite_test.gd (runs tests/unit/impact_table_case.gd and tests/unit/combat_helper_owners_case.gd)
- tests/first_steps_test.gd
- tests/first_steps_plate_test.gd
- tests/boss_flow_test.gd
- tests/grapple_muts_test.gd
- tests/presentation_juice_test.gd
- tests/player_fx_test.gd
- tests/special_cues_test.gd
- tests/foreman_sync_test.gd
- tests/enemy_dispatcher_test.gd
- tests/enemy_foreman_test.gd
- tests/enemy_linker_test.gd
- tests/enemy_splitter_test.gd
- tests/special_audio_test.gd
- tests/machine_fx_test.gd
- tests/dig_combat_test.gd

**Risks.**
- combat.gd is named by many tests, so the plain sketch:fast call will be long. Make one call and wait for it in the foreground as the rules say.
- If the writer adds the BossAttacks preload line above line 67 in combat.gd and deletes line 67, the lines in between shift by one. No live citation was found for combat.gd lines 62-66. code_citations_case HISTORY cites combat.gd:488, which is below 67, so the net shift there is zero.
- first_steps.gd now reads a static list instead of the spawner's constant. With a spawner that has resolve() but no CONTACT_KINDS it now works where it used to error. In the game the spawner is combat.gd, whose list was equal, so the player sees no difference.
- Shared file: every unit regenerates scripts/sketch-lint.baseline.json, and G42 changes L14 call binding. Whichever lands second regenerates the baseline on the new base.
- T22 (LEAD-324) touches attack_budget_test.gd, whose stale comments point at combat_helper_owners_case.gd. If T22's brief also edits combat_helper_owners_case.gd, the two units overlap on that file: land K7 first or move K7's two guards to shared_number_owners_case.gd. No other file overlap was found with K8 (warden, plated_brute, weapon_driver and player_ball charge fields, tests/player_fx_test.gd, tools/bot_driver.gd), G41 (scripts/gate and selection scripts), G42 (sketch-lint.mjs, comment-lines.mjs, token-diff.mjs, strip-comments.test.mjs, bmb_seams_case.gd), B12, D9, V10 or C17. K7 has no ordering constraint and can land alongside them.

**Not settled.**
- Not run: whether the plain sketch:fast call picks unit_suite_test for the changed tests/unit cases. If the run summary does not list it, run it as a separate `--test unit_suite_test` call.
- Which of the two guard patterns for the contact kinds is better: by value with a ratchet list of three files, or by name with [boss_attacks.gd, warden.gd]. Both are small; the value pattern also catches copies under other names.
- Exact paths and order that SourceScan.matching returns: whether they are sorted, which affects the expected array literal. The writer sees this on the first run.
- Not checked by running Godot: that the packed export always contains special_cues.gd. It must, since combat.gd, audio.gd and machine_fx.gd preload it, so this was settled by reading only.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- No claim is wrong in substance. I re-ran the searches with matching results: `git grep -n -P 'CONTACT_KINDS'` printed 37 lines with the same six declarations and the same readers (combat.gd 624/666/889/902/1102/1177/1248, grapple_mutations.gd 521/600, first_steps.gd 139, boss_spawner_double.gd 3/57, test_tool_owners_test.gd 63, juice.gd 431, player_fx.gd 450, impact_table_case.gd 32/45). `special_tell.emit("tell")` appears in src only at the five fallback sites. `\.(CUES|SPECIAL_CUES)\b` and string reads of these names reach none of the four enemy scripts.
- Unsettled item 1 is settled. scripts/sketch-fast.mjs:104-113 puts tests/unit_suite_test.gd and tests/test_tool_owners_test.gd in ALWAYS, so the plain call always runs both. No extra `--test unit_suite_test` call is needed.
- Unsettled item 3 is settled. SourceScan.sources sorts its paths (tests/support/source_scan.gd:43), and matching() returns the keys in that order. Expected arrays are sorted res:// paths.
- Risk 3 (first_steps with a spawner that has resolve() but no CONTACT_KINDS) cannot happen. Only combat.gd:1167 and tests/doubles/boss_spawner_double.gd:66 define resolve(), and both have the list today.
- The value-pattern guard is the weaker of the two options. It pins redline.gd SPEND_KINDS and hotwire_rules.gd ELIGIBLE as expected entries, and nobody has decided whether those are the same fact (destructibles_combat_test.gd:286 pins SPEND_KINDS as its own fact). It also misses the six inline literals.

**Overlap with the unit in flight.**
- No file-level overlap with B12, D9, V10 or C17. Their 'Other units are in flight' paragraphs name combat.gd, boss_attacks.gd, dispatcher.gd and README.md only as files of C15 and B13, which have both landed. combat_helper_owners_case.gd was T20's, also landed. The D9 merge (f328f2fc3) cites no symbol K7 deletes on any stage page.
- Every unit regenerates scripts/sketch-lint.baseline.json. K7 removes only the L14 keys dispatcher.gd:_special_cues and :_special_cues_checked. G42 (LEAD-325) changes how L14 binds calls, so whichever of the two lands second regenerates the baseline on the new base.
- T22 (LEAD-321) owns tests/anim_tell_fit_test.gd, whose labels cite lines in foreman.gd, dispatcher.gd and splitter.gd. The constants now sit at foreman 19 (HORN_LEAD), dispatcher 29 (WARN) and splitter 25 (POP_DELAY). K7 leaves them there only if it replaces the cue path constants in place (dispatcher:5, foreman:3, linker:7, splitter:3). With that, the two units can land in either order.
- T22 (LEAD-324) deletes comments in tests/attack_budget_test.gd that point at combat_helper_owners_case.gd; it does not need to edit that case. If T22's brief does edit it, land K7 first.
- K8 (LEAD-314) works on warden.gd's _charging/_charge_time/_charge_len, weapon_driver.gd, tests/player_fx_test.gd and tools/bot_driver.gd. K7 edits none of those; player_fx_test.gd is only one of K7's focused tests. G41 works in scripts/ci and scripts/gate and does not overlap.

**The plan the check recommends.** Keep the scope's plan, with three changes that leave less code and fewer moving parts.

(1) Guards: use one name-based guard in combat_helper_owners_case.gd instead of the value-based ratchet plus the token added to the doubles: `t.eq(..., SourceScan.matching(t, [\"res://src\", \"res://tests\", \"res://tools\"], DECL + \"const\\\\s+CONTACT_KINDS\\\\b\"), [\"res://src/combat/boss_attacks.gd\", \"res://src/combat/warden.gd\"])`. Scanning tests also covers the doubles, so the token added to test_tool_owners_test is redundant. Delete that file's :63 equality check either way. Optionally add a reach guard: `SourceScan.matching(t, roots, \"(?<![A-Za-z0-9_])[a-z_]\\\\w*\\\\.CONTACT_KINDS\\\\b\")` == []. That pattern catches combat./spawner. reads but not BossAttacks. The special_tell guard stays as scoped.

(2) Placement in combat.gd: put `const BossAttacks := preload(...)` where `const CONTACT_KINDS` stands at :67, or append it at the end of the preload block at :63. Nothing cites lines 62-67, and either way leaves every line from :68 on where it is.

(3) README: update row 25 (boss_attacks.gd), which still reads only 'what the boss attack decks share...', to also name the contact kinds. After K7, combat, presentation and ui read that list there. It is the same file as LEAD-315, so this adds no file.

Alternative weighed and not recommended for K7: put the home one layer lower, in src/movement/contact.gd. juice.gd already preloads it, player_ball.gd:31-33 already holds STOMP/RAM/SLAM, and boss_attacks.gd never reads its own CONTACT_KINDS (one hit, the declaration). From movement, build-layer hotwire_rules.gd ELIGIBLE could share the list later. It would add boss.gd, mind.gd, waking.gd, mind_attacks.gd, mind_plate_reach_test.gd and boss_attacks.gd to K7 (about 22 files) and reopen C15's choice. Record it in the follow-up lead with the six inline literals (chaser.gd:404, dunk.gd:43, line_cutter.gd:276, prop_crew.gd:238, ultimate.gd:262, audio.gd:3889). Each of those files can already load BossAttacks.

**What the brief must carry.**
- Commit grouping, as hard limit 4 requires. Deleting `const CONTACT_KINDS` from boss_spawner_double.gd, changing first_steps.gd:139 and deleting test_tool_owners_test.gd:63 go in one commit. :63 names BossDouble.CONTACT_KINDS and Combat.CONTACT_KINDS, which would fail to compile, and every_script_compiles_test is in ALWAYS. Deleting juice.gd:38 goes in the same commit as changing impact_table_case.gd:32/45, which may then drop its Juice preload because it uses Juice nowhere else.
- Replace the four cue path constants in place, and the brief should say this binds: dispatcher.gd:5 `SPECIAL_CUES`, foreman.gd:3 `SPECIAL_CUES`, linker.gd:7 `CUES` and splitter.gd:3 `CUES` each become `const SpecialCues := preload("res://src/combat/special_cues.gd")`. That keeps foreman HORN_LEAD:19, dispatcher WARN:29 and splitter POP_DELAY:25 where T22's label fix will cite them.
- Keep every `signal special_tell` declaration. enemy_dispatcher_test.gd:98, enemy_foreman_test.gd:76, enemy_splitter_test.gd:89 and enemy_linker_test.gd:115/204 connect through `x.special_tell.connect(...)`, and linker.gd:176 still emits "cut". Once the else-branches go, Godot's analyzer may flag the declared signal as unused inside dispatcher.gd, foreman.gd and splitter.gd. That shows only in the editor: no setting in project.godot raises it, game_events.gd already declares 133 signals it never emits, and every_script_compiles_test fails only on compile errors. Add no @warning_ignore.
- Behaviour proof for the PR text. special_cues.gd preloads nothing, and combat.gd:46, audio.gd:44 and machine_fx.gd:9 already preload it, so the `if ResourceLoader.exists` branch always ran. SpecialCues.tell(self) runs the same attach, listener check and push_warning as before. Dispatcher.warm_shared() stays, since combat.gd:1424 and dig_combat_test.gd:364 call it; only its `_get_special_cues()` line goes. sketch-lint's script graph already counts the `"res://src/...gd"` string constants as edges (buildScriptGraph), so L16 and L20 do not change. boss_attacks.gd loads only movement/tuning.gd, which loads nothing.
- Settled facts the writer can rely on: unit_suite_test and test_tool_owners_test always run in the plain sketch:fast call (sketch-fast.mjs ALWAYS), and SourceScan returns sorted res:// paths.
- Pins checked and unaffected: world_reach_ins_case.gd counts private reaches by string name (dispatcher 2, foreman 1, combat 1, grapple_mutations 1), and none of the deleted lines is one; its PRELOAD_ALIAS scan guards only world and park modules. flash_comfort_case.gd's exact strings, threat_sites_test.gd's sites, bmb_seams_case.gd's `._rest` allow-list and boss_owners_test.gd are untouched. arc_mark_test.gd reads only ARC_MARK_* from combat's constant map. fua_rescue_identifier_test.gd sees no clash, because no script declares class_name SpecialCues or BossAttacks. Nothing reads CONTACT_KINDS, CUES or SPECIAL_CUES through get(), call(), has_method(), a .tscn or .tres file, or a uid. No file is moved.
- Update the boss_attacks.gd row of src/combat/README.md (line 25) to also name the contact kinds, together with the LEAD-315 fix on line 15. Neither line is a dated record: scripts/ci/dated-records.json lists no src/ or tests/ path.
- The PR should say that combat.gd and grapple_mutations.gd are files the scrapkeep-verify-formal models cover (scripts/gate/model-receipts.mjs reports drift for any change since the sync commit). K7 does not touch combat's queues, so no model changes; resyncing is the Gate's job.
- Record a new lead rather than widening K7. The inline literals at chaser.gd:404, dunk.gd:43, line_cutter.gd:276, prop_crew.gd:238, ultimate.gd:262 and audio.gd:3889 are the same membership fact. hotwire_rules.gd ELIGIBLE, redline.gd SPEND_KINDS and companion.gd:220 each need their own same-fact decision. The lead should also say whether the home belongs one layer lower, in src/movement/contact.gd.
