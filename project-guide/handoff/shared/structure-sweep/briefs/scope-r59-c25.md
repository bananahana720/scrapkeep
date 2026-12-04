# Scope of unit C25, round 59

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C25: delete the forwarding copies lint rule L26 lists (LEAD-69), plus the public instance copy warden_ring.gd crack_backing

**Why.** Lint rule L26's baseline in scripts/sketch-lint.baseline.json at 9971417d3 has 33 keys. 16 of them are the src/core/stage_defs.gd table statics, which LEAD-28 keeps. That leaves 17 one-line forwarding copies, and 16 of them are dead weight. Each just calls the same name on the owner script, and every caller can call the owner directly. The plan also deletes warden_ring.gd crack_backing, which is the same kind of copy but is not on L26's list (instance and public), and optionally OddsReadout.text, a renamed copy with no caller outside a test. One copy should stay. src/combat/actives/active_rack.gd _row is a seam that tests override: tests/active_offers_test.gd (class TestRack) and tests/active_rockets_test.gd (class WindupRack, which calls super._row) both extend active_rack.gd and override _row. Deleting it would force a test rewrite that rule 1 does not allow. After the unit, L26 has 17 keys left (the 16 stage_defs keys plus active_rack._row), and the L26 tree test still holds. Every change only swaps which name is called, for the identical function, so nothing a player sees or hears changes. The work is about 34 mostly one-line edits, which fits one writer in one session.

**Files it would change.**
- scripts/sketch-lint.baseline.json
- sketches/core-loop/src/build/build.gd
- sketches/core-loop/src/build/maker_sets.gd
- sketches/core-loop/src/build/maker_bonuses.gd
- sketches/core-loop/src/build/shop.gd
- sketches/core-loop/src/build/parts.gd
- sketches/core-loop/src/presentation/grapple_rig.gd
- sketches/core-loop/src/combat/grapple_mutations.gd
- sketches/core-loop/src/combat/micro_mutations.gd
- sketches/core-loop/src/combat/orbital_satellites.gd
- sketches/core-loop/src/combat/combat.gd
- sketches/core-loop/src/core/camp_lines.gd
- sketches/core-loop/src/presentation/reward_ceremony.gd
- sketches/core-loop/src/presentation/tune_moments.gd
- sketches/core-loop/src/ui/customize_page.gd
- sketches/core-loop/src/ui/odds_readout.gd
- sketches/core-loop/src/world/camp_sandbox.gd
- sketches/core-loop/src/ui/camp_enemy_picker.gd
- sketches/core-loop/src/presentation/warden_ring.gd
- sketches/core-loop/tools/park_graph.gd
- sketches/core-loop/assets/park/park_crown/graph.json
- sketches/core-loop/assets/park/park_dam/graph.json
- sketches/core-loop/assets/park/park_flume/graph.json
- sketches/core-loop/assets/park/park_islands/graph.json
- sketches/core-loop/assets/park/park_pit/graph.json
- sketches/core-loop/assets/park/park_sinkhole/graph.json
- sketches/core-loop/assets/park/park_test/graph.json
- sketches/core-loop/tests/camp_scrapbook_test.gd
- sketches/core-loop/tests/camp_sandbox_test.gd
- sketches/core-loop/tests/first_win_secrets_test.gd
- sketches/core-loop/tests/moss_last_call_test.gd
- sketches/core-loop/tests/risk_reward_distribution_test.gd
- sketches/core-loop/tests/tune_moments_test.gd
- sketches/core-loop/tests/tune_pack_test.gd
- sketches/core-loop/tests/pocket_draw_test.gd
- sketches/core-loop/tests/unit/ui_owners_case.gd
- sketches/core-loop/tests/unit/bmb_seams_case.gd
- sketches/core-loop/tests/unit/maker_sets_case.gd

**Searches it ran.**
- Baseline: git show 9971417d3:scripts/sketch-lint.baseline.json, read with python json, key L26. 33 keys: 16 in src/core/stage_defs.gd and 17 others (build.gd:resolve, maker_sets.gd:maker_of, parts.gd: grapple_mutation, grapple_mutation_id_of, has_micro_mutation and micro_mutation, active_rack.gd:_row, combat.gd:_hp_of, camp_lines.gd:is_won, reward_ceremony.gd:relic_of, tune_moments.gd: manifest_of and theme_of, customize_page.gd:owns, odds_readout.gd:odds_for, camp_sandbox.gd:name_of, tools/park_graph.gd: _pay and _within).
- Copy bodies: git show 9971417d3:sketches/core-loop/src/<file> | grep -n -P -A2 '^(static )?func <name>\(' for each key. Every body is one `return Owner.same_name(args)`. None of the owner files has a class_name; all are reached through preload aliases. A search for each preload path found these aliases: Build (5), MakerSets (16), Parts (147, plus PartsScript 2 and one each of Dictionary, def and parts), CampLines (3), RewardCeremony (5) and Ceremony (2), TuneMoments (8), Customize (6), CustomizePage (2) and page (1), OddsReadout (2), Sandbox (3) and CampSandbox (1), WardenRing (2).
- Callers. Path set used throughout: sketches/core-loop/*.gd *.tscn *.tres *.json *.tsv. resolve: git grep -n -P '\bBuild\.resolve\b|(?<![\w.])resolve\(|"resolve"' and git grep -n -P '\w+\.resolve\(' found 0 callers of Build.resolve. The "resolve" strings in juice.gd and first_steps.gd are combat's spawner.resolve.
- git grep -n -P '\bmaker_of\b': MakerSets.maker_of has 2 internal calls (maker_sets.gd lines 45 and 59), 3 calls in src (maker_bonuses.gd 290, shop.gd 669 and 738) and test calls in moss_last_call_test (120, 125), risk_reward_distribution_test (277), unit/bmb_seams_case (115) and unit/maker_sets_case (16, 18, 21, with two calls on 21).
- git grep -n -P '\b(grapple_mutation|grapple_mutation_id_of|has_micro_mutation|micro_mutation)\b' with PartMutations.* calls excluded. Parts.grapple_mutation: grapple_rig.gd 277 and 302. Parts.grapple_mutation_id_of: grapple_mutations.gd 71, 82 and 91; grapple_rig.gd 287. Parts.has_micro_mutation: micro_mutations.gd 71; orbital_satellites.gd 271. Parts.micro_mutation: micro_mutations.gd 81; orbital_satellites.gd 618, 731, 829, 879, 964, 984, 1008, 1028, 1044 and 1063. No test calls these four. The fx.micro_mutation and has_method("micro_mutation") hits are item_effects instance methods, not Parts.
- git grep -n -P '\._row\(|"_row"' plus the internal uses: active_rack.gd calls _row 13 times internally (one of them through row_of). tests/active_rockets_test.gd:17 calls super._row, and tests/active_offers_test.gd overrides _row. So it is a seam, and it stays.
- git grep -n -P '\b_hp_of\b': 2 internal calls, combat.gd 722 (_door_announce) and 1080 (trail_deal). No test reaches it.
- is_won: camp_lines.gd 117, 158 and 161 internally; tests/camp_scrapbook_test.gd line 80 (3 calls) and line 121 (1 call). relic_of: reward_ceremony.gd 343 only. theme_of: only tests/tune_moments_test.gd:70 (TuneMoments.theme_of). manifest_of: tune_moments.gd 75 and tests/tune_pack_test.gd:17.
- Owns: git grep -n -P '(?<![.\w])owns\(' and '\.owns\(' found customize_page.gd 556, 587, 603 and 670 internally, plus tests/first_win_secrets_test.gd:187 (CustomizePage.owns).
- odds_for: git grep '\bodds_for\b' found no src caller of OddsReadout.odds_for; the only one is tests/unit/ui_owners_case.gd:39. For OddsReadout in general, git grep 'odds_readout\.gd|OddsReadout' found screens.gd using only results_text. OddsReadout.text is also a renamed copy of ItemGen.odds_text, and its only caller is ui_owners_case.gd:41.
- name_of: git grep -n -P '(Sandbox|CampSandbox|sandbox|_sandbox)\.name_of\(' found camp_enemy_picker.gd 90, 199, 200 and 252, and tests/camp_sandbox_test.gd 47, 50 and 51.
- crack_backing: git grep '\bcrack_backing\b' found warden_ring.gd 170 and 181 internally. warden_ring_test already calls BossPlate.crack_backing.
- _pay and _within: inside tools/park_graph.gd, _pay is called at 1128 and 1912 and _within at 1286, 1299 and 1914. git grep -n -P '\._pay\(|\._within\(|"_pay"|"_within"' found one outside call, tests/pocket_draw_test.gd:204 (Rules._pay, where Rules is preload("res://tools/park_graph.gd")).
- Hash pins: tools/park_graph.gd lists itself in TOOL_FILES. tool_sha256() hashes that file's bytes, and freshness() checks the hash against tool_sha256 in each of the seven assets/park/*/graph.json files. Unit G26 (commit 428913359) moved those seven pins by hand without rerunning the tool. git grep 'graph\.json' with sha|hash in scripts, src and tools found no other pin over graph.json. git grep -n -P '(build/build|maker_sets|...|camp_enemy_picker)\.gd' found these tests reading touched files as text: movement_owners_test, w47_h2_heroes_test, weapon_driver_test, combat_helper_owners_case, new_world_cost_test PINS (parts.gd: 1 world site, not in a forwarder), find_in_fight_test and colour_meanings. None of them pins a forwarder's text.
- Lint side effects: the L20 layer order is core<movement<build<combat<boss<world<presentation<ui. Every new edge points down or stays in one layer: maker_bonuses to parts, grapple_rig/grapple_mutations/micro_mutations/orbital_satellites to part_mutations, camp_enemy_picker to roster. Each caller already loads its owner indirectly through the forwarder file, so a direct edge can create no new L16 cycle. Checking the baseline L16 list for the touched files found only roster*.gd and park_placement.gd, and this plan removes no edge from either. The warden_ring to boss_plate L20 entry stays, because warden_ring still uses BossPlate.
- Formal coverage: .agents/skills/scrapkeep-verify-formal/references cover combat.gd (deferred-coverage, weaponcadence-coverage and yardlock-coverage), grapple_mutations.gd (deferred-coverage), build/build.gd (destructibles-coverage) and build/parts.gd (yardlock-coverage).
- Docs: git grep for the forwarder names in *.md found only pool.tsv, frozen survey pages (ui.md and world.md, both listed in scripts/ci/dated-records.json) and DESIGN-NOTES.md:2516. That DESIGN-NOTES line names boss_plate.gd's crack_backing, which stays, and it is a log page anyway. No doc states the L26 count of 33.

**Parts.**
- **1. Build.resolve (no callers).** Delete static func resolve from src/build/build.gd (lines 344-345). The Elements preload stays because lines 815, 821 and 823 still use it.
- **2. MakerSets.maker_of.** Delete static func maker_of from src/build/maker_sets.gd (lines 15-16). In the same file, lines 45 and 59 become Parts.maker_of. src/build/shop.gd 669 and 738 become Parts.maker_of (shop already loads Parts). src/build/maker_bonuses.gd 290 becomes Parts.maker_of, and that file gets a new `const Parts := preload("res://src/build/parts.gd")`; MakerSets stays there for SETS and counts. Tests become Parts.maker_of: moss_last_call_test 120 and 125, risk_reward_distribution_test 277, unit/bmb_seams_case 115, unit/maker_sets_case 16, 18 and 21. All of these tests already load Parts.
- **3. Parts mutation forwarders.** Delete micro_mutation, has_micro_mutation, grapple_mutation_id_of and grapple_mutation from src/build/parts.gd (lines 159-173). The PartMutations preload stays in parts.gd for the GRAPPLE_* constants and other calls. The callers move to PartMutations.<same name>. grapple_rig.gd 277, 287 and 302: add a PartMutations preload and keep Parts. grapple_mutations.gd 71, 82 and 91: add a PartMutations preload and keep Parts for active_grapple_mutations. micro_mutations.gd 71 and 81: Parts has no other use there, so replace the Parts preload with the PartMutations preload. orbital_satellites.gd 271 and its 10 micro_mutation sites: add a PartMutations preload and keep Parts for Parts.def.
- **4. Combat._hp_of.** Delete func _hp_of from src/combat/combat.gd (lines 1058-1059). Lines 722 (_door_announce) and 1080 (trail_deal) become DamageDoor.hp_of(enemy). combat.gd is a covered file, so the PR text records the covered lines and states that no modelled state changed, in LEAD-169's form.
- **5. CampLines.is_won.** Delete static func is_won from src/core/camp_lines.gd (lines 153-154). Lines 117, 158 and 161 become ScrapbookStore.is_won. In tests/camp_scrapbook_test.gd, line 80's three calls become Store.is_won. On line 121, delete the trailing `and CampLines.is_won(only_won)`, which would otherwise duplicate the `Store.is_won(only_won)` before it. The brief must name that deletion, because rule 1 otherwise only allows switching to the owner.
- **6. RewardCeremony.relic_of.** Delete static func relic_of from src/presentation/reward_ceremony.gd (lines 141-142). Line 343 becomes Relics.relic_of.
- **7. TuneMoments.theme_of and manifest_of.** Delete both functions from src/presentation/tune_moments.gd (lines 57-62). Line 75 (_pack_on_disk) becomes PhaseMusic.manifest_of. tests/tune_moments_test.gd:70 becomes PhaseMusic.theme_of, and tests/tune_pack_test.gd:17 becomes PhaseMusic.manifest_of. Each test gets `const PhaseMusic := preload("res://src/presentation/phase_music.gd")`.
- **8. CustomizePage.owns.** Delete static func owns from src/ui/customize_page.gd (lines 543-544). Lines 556, 587, 603 and 670 become CosmeticWear.owns. tests/first_win_secrets_test.gd:187 becomes CosmeticWear.owns with a new `const CosmeticWear := preload("res://src/core/cosmetic_wear.gd")`; CustomizePage stays there for .new().
- **9. OddsReadout.odds_for (and optionally text).** Delete static func odds_for from src/ui/odds_readout.gd (lines 7-8) and its now-unused Parts preload. In tests/unit/ui_owners_case.gd, delete lines 38-39 (`var cid` and the check that only pins the forwarder) and the Parts preload, which nothing else there uses. Recommended, if the brief names it: also delete static func text, a renamed copy of ItemGen.odds_text that only ui_owners_case.gd:41 calls. That means also deleting the ItemGen preload from odds_readout.gd and lines 40-41 plus the OddsReadout preload from ui_owners_case.gd. ItemGen stays there for line 42, and odds_readout.gd keeps only results_text, which screens.gd uses.
- **10. CampSandbox.name_of.** Delete static func name_of from src/world/camp_sandbox.gd (lines 105-106); Roster stays in use there. src/ui/camp_enemy_picker.gd 90, 199, 200 and 252 become Roster.name_of, with a new `const Roster := preload("res://src/combat/roster.gd")`. That is a downward load; the picker already reaches roster through camp_sandbox, and boss_plate.gd already loads roster from src/ui. tests/camp_sandbox_test.gd 47, 50 and 51 become Roster.name_of; that test already loads Roster.
- **11. WardenRing.crack_backing (not on L26's list).** Delete func crack_backing from src/presentation/warden_ring.gd (lines 122-123). Lines 170 and 181 become BossPlate.crack_backing(). No outside caller exists.
- **12. tools/park_graph.gd _pay and _within (own commit, last).** Delete the static functions _pay and _within (lines 1272-1277). Lines 1128 and 1912 become Placement.pay, and lines 1286, 1299 and 1914 become Placement.within. tests/pocket_draw_test.gd:204 goes from Rules._pay to Placement.pay, with a new `const Placement := preload("res://src/world/park/park_placement.gd")`. Because the tool hashes its own text, set tool_sha256 in the seven assets/park/*/graph.json files to the new value. Read that value from park_graph_test's freshness message ("the tool is ...") or from a scratch-HOME SceneTree probe of load("res://tools/park_graph.gd").tool_sha256(). Do not rerun the tool; graph.bin and the other hashes stay as they are (this follows G26's commit 428913359).
- **13. Lint baseline.** Remove the 16 keys that no longer offend from L26 in scripts/sketch-lint.baseline.json: build.gd:resolve, maker_sets.gd:maker_of, the four parts.gd keys, combat.gd:_hp_of, camp_lines.gd:is_won, reward_ceremony.gd:relic_of, the two tune_moments.gd keys, customize_page.gd:owns, odds_readout.gd:odds_for, camp_sandbox.gd:name_of and the two park_graph.gd keys. 17 keys stay: the 16 stage_defs statics and active_rack.gd:_row. Do each removal in the same commit as its copy's deletion, because the lint fails a stale key.

**Left, with reasons.**
- src/combat/actives/active_rack.gd _row stays, and so does its L26 key. tests/active_offers_test.gd (TestRack) and tests/active_rockets_test.gd (WindupRack, which calls super._row and injects windup 0.5) override it as a seam. Removing it means rewriting both tests, which rule 1 forbids. It belongs in LEAD-28's kept list beside the stage_defs statics.
- The 16 src/core/stage_defs.gd statics stay (LEAD-28: StageDefs is passed as a value at five sites).
- Other near-copies L26 does not see in the touched files are out of scope: parts.gd active_grapple_mutations (with different arguments) and the GRAPPLE_SWAP_SLOTS/GRAPPLE_MUTATIONS constant copies. List them as candidates only.
- Changing L26 to see renamed or public instance copies (like crack_backing and OddsReadout.text) or overridden seams is out of scope; record it as a lead if wanted.
- Frozen survey pages ui.md and world.md still mention OddsReadout.odds_for. They are dated records and must not be edited.

**Done looks like.** Done means all of these hold. git grep -n -P '\\b(MakerSets|Build|CampLines|RewardCeremony|TuneMoments|CustomizePage|OddsReadout|Sandbox)\\.(maker_of|resolve|is_won|relic_of|theme_of|manifest_of|owns|odds_for|name_of)\\(' 9971417d3-successor -- sketches/core-loop prints nothing. git grep -n -P 'Parts\\.(micro_mutation|has_micro_mutation|grapple_mutation_id_of|grapple_mutation)\\(|\\b_hp_of\\b|\\bcrack_backing\\(\\)' -- sketches/core-loop/src finds only boss_plate.gd's own crack_backing and its in-file calls. git grep -n -P '\\b_pay\\(|\\b_within\\(' -- sketches/core-loop/tools/park_graph.gd sketches/core-loop/tests/pocket_draw_test.gd prints nothing. The L26 list in scripts/sketch-lint.baseline.json has 17 keys (16 stage_defs plus active_rack.gd:_row). npm run sketch:lint passes. node --test scripts/sketch-lint.test.mjs passes, including the L26 tree test. Every park freshness check passes with the seven moved tool_sha256 pins. One plain npm run sketch:fast -- --base origin/entropy/gate is green, or any red is shown to be red on the base as well. The PR text lists every moved caller, the deleted copies, the deleted test checks (ui_owners_case odds_for, and text if taken; the camp_scrapbook_test line 121 conjunct) and the covered-file lines in combat.gd, grapple_mutations.gd, build.gd and parts.gd.

**Focused tests.**
- node --test scripts/sketch-lint.test.mjs
- tests/unit_suite_test.gd (runs unit/ui_owners_case, unit/bmb_seams_case, unit/maker_sets_case, unit/combat_helper_owners_case)
- tests/camp_scrapbook_test.gd
- tests/camp_sandbox_test.gd
- tests/first_win_secrets_test.gd
- tests/moss_last_call_test.gd
- tests/risk_reward_distribution_test.gd
- tests/tune_moments_test.gd
- tests/tune_pack_test.gd
- tests/phase_music_test.gd
- tests/pocket_draw_test.gd
- tests/park_graph_test.gd
- tests/warden_ring_test.gd
- tests/relics_run_test.gd
- tests/find_in_fight_test.gd
- tests/visible_odds_test.gd
- tests/shop_hook_stock_test.gd
- tests/build_synergy_test.gd
- tests/combat_resolve_part_test.gd
- tests/damage_shown_equals_removed_test.gd
- tests/w47_h2_heroes_test.gd
- tests/weapon_driver_test.gd
- tests/active_rockets_test.gd
- tests/active_offers_test.gd

**Risks.**
- Changing tools/park_graph.gd changes tool_sha256, so all seven assets/park/*/graph.json files go stale until their pins move. Changing those seven files also makes sketch:fast pick the heavy park_park_* and map-standard tests, which lengthens the run. If that is too slow or the Gate wants a smaller diff, split part 12 (park_graph, pocket_draw_test and the seven pins) into its own slice C25b; parts 1-11 and 13 are whole without it.
- These files are formal-model covered: combat.gd (deferred effects, weapon cadence, yard lock), grapple_mutations.gd (deferred effects), build/build.gd (destructibles) and build/parts.gd (yard lock). The changes there only delete copies and requalify calls to identical functions. The Gate should append them to LEAD-169, as with C22.
- Deleting the test checks needs the brief's say-so. Rule 1 lets a test change only to call the new owner, but ui_owners_case.gd:39 (and :41) pin nothing except the copy, and camp_scrapbook_test.gd:121's last conjunct would become a duplicate. The brief must name these deletions, or the writer will report BLOCKED.
- File-level overlaps with this round's candidates. T31 (tests/c*.gd) shares camp_scrapbook_test.gd and camp_sandbox_test.gd. T32 (tests/p*.gd) shares pocket_draw_test.gd. C27 (private reaches into the spawner) very likely touches src/combat/combat.gd; C25 changes three lines there. Land T31 and T32 first: their strip is a codemod proved by a token diff against a fixed base, and C25's one-to-three-line edits in those tests rebase trivially. C25 and C27 can land in either order, since the combat.gd lines differ. No overlap with in-flight T29 (tests/b*.gd; bmb_seams_case is under tests/unit) or T25 (tree_bot_test, seed_replay_test, sketch-fast.mjs, selection-mutation.test.mjs). G51 changes the lint test and fixtures, not the baseline, so there is no file overlap unless it adds baseline keys.

**Not settled.**
- The exact new tool_sha256 value for tools/park_graph.gd needs one Godot run; I did not run Godot.
- Whether to include OddsReadout.text. It has no src caller and is a renamed copy L26 cannot see, but LEAD-69 does not name it; the brief has to decide.
- C27's exact file set is unknown at 9971417d3: no pool row names that unit. That it overlaps combat.gd is an inference.
- Whether T33's label fixes reach any test this unit edits. I could not settle that without T33's scope.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- sketches/core-loop/src/build/SEAMS.md:50 is a live seam page, not a dated record (scripts/ci/dated-records.json does not list it, and no check reads it). It says "`build.resolve(element_id, material_id) -> Dictionary` is the pure table row, with nothing applied" and offers it to any module. Deleting Build.resolve leaves that page pointing at a function that no longer exists. The line must name `Elements.resolve(element_id, material_id)` in `src/build/elements.gd` (src/build/element_field.gd:209 already calls it) in the same commit as the deletion. SEAMS.md is not in files_owned.
- project-guide/handoff/STRUCTURE-SWEEP.md:540 is under "Waiting on Andrew" and already names `OddsReadout.odds_for` and `OddsReadout.text`, which only tests/unit/ui_owners_case.gd calls. It recommends deleting both. This is a record, not a caller. The Gate should clear that line when C25 lands; the writer does not edit it.
- No code caller was missed. I searched every gd, tscn, tres, json, tsv, mjs, .agents and md file with `git grep -c -w <name>` for all 17 names plus `text`, with `\.<name>\b(?!\s*\()` for references taken without a call, with quoted-name forms for call(), has_method() and Callable(), with `extends "res://<forwarder>.gd"` and `extends <Class>`, and with class_name. Every hit outside the scout's list belongs to another function of the same name: Combat.resolve or spawner.resolve, Cosmetics.resolve, Codex.name_of, Relics.name_of, Triggers.name_of, ItemEffects.micro_mutation, MicroMutations.has_micro_mutation, the parts.gd "maker_of" ops Callable on Parts.maker_of, boom_tender, destructibles or reward_ceremony _pay, and terrain_faces, traversal_line or world_launch_test _within.

**Claims in the scope that are wrong.**
- Docs claim: "git grep for the forwarder names in *.md found only pool.tsv, frozen survey pages (ui.md and world.md) and DESIGN-NOTES.md:2516". That misses two pages. src/build/SEAMS.md:50 documents build.resolve as a public seam and is live. STRUCTURE-SWEEP.md:540 holds the waiting question on OddsReadout.odds_for and text. The scout's search left out `resolve` because the word is so common. `git grep -n -P 'build\.resolve' 9971417d3` prints only SEAMS.md:50.
- Unsettled item "the exact new tool_sha256 value needs one Godot run" is wrong: no Godot run is needed. tools/park_graph.gd tool_sha256() is SHA-256 over the bytes of tools/park_graph.gd, then src/world/park/park_graph.gd, then src/world/park/park_placement.gd, followed by the UTF-8 text `["headframe", "sinkhole", Vector3(0, 0, -38), 21.0, 40.0]`. I rebuilt that in Python from `git show 9971417d3:<path>` bytes and got a25dee3ab15a359d4c590fb9a8756dfec5673e91e43a4308bbb3978952c38af5, the exact value pinned in all seven assets/park/*/graph.json files (`git grep -h '"tool_sha256"' -- 'assets/park/*/graph.json' | sort | uniq -c` prints 7 identical lines). So the pins are fresh at the tip, and the writer can compute the new value the same way. park_graph_test still confirms it.
- Unsettled item "whether to include OddsReadout.text; LEAD-69 does not name it": the decision already exists. STRUCTURE-SWEEP.md:540 recommends deleting both odds_for and text, and "Neither blocks anything". Rule 4 (a delete unit whose brief names the deletion, under ruling es) covers it. Include text.
- Formal coverage claim is incomplete. build/build.gd is covered by .agents/skills/scrapkeep-verify-formal/references/coverage.md (the run-flow model, `_on_gate_chosen`) as well as by destructibles-coverage.md. The PR text and the LEAD-169 note should name both models for build.gd.

**Overlap with the unit in flight.**
- T31 (tests/c*.gd comment strip): shares tests/camp_scrapbook_test.gd (lines 80 and 121) and tests/camp_sandbox_test.gd (lines 47, 50 and 51). Land T31 first; C25's one-line edits rebase trivially.
- T32 (tests/p*.gd comment strip): shares tests/pocket_draw_test.gd (line 204 plus one new preload). Land T32 first. T32 does not touch tools/park_graph.gd or graph.json.
- C27 (private reaches into the effects pool and the spawner): very likely touches src/combat/combat.gd and perhaps tests/unit/combat_helper_owners_case.gd. C25 changes only combat.gd lines 722, 1058-1060 and 1080, so either order works; the second to land rebases.
- D14 (design-page pointers and claims left outside D13): may claim src/build/SEAMS.md, which C25 must now edit at line 50. If D14's scope includes SEAMS.md, give that one-line pointer to whichever unit lands first, and tell the other unit.
- No file overlap with in-flight T29 (top-level tests/b*.gd; C25 touches tests/unit/bmb_seams_case.gd, not tests/b*) or T25 (tree_bot_test, seed_replay_test, sketch-fast.mjs, selection-mutation.test.mjs). No overlap with G51 (sketch-lint.test.mjs fixtures, not the baseline; C25 does not edit sketch-lint.test.mjs), C26 (consumables.gd and w50_asset_hooks.gd) or T33, as far as can be seen; none of C25's edited check labels holds a closing bracket.

**The plan the check recommends.** The scout's plan stands, with three changes. (1) Include OddsReadout.text, as STRUCTURE-SWEEP.md:540 already recommends. src/ui/odds_readout.gd then keeps only results_text and loses both its ItemGen and its Parts preloads. tests/unit/ui_owners_case.gd loses lines 38-41 and its OddsReadout and Parts preloads, and keeps ItemGen for line 42. (2) In the commit that deletes Build.resolve, change src/build/SEAMS.md:50 to name `Elements.resolve(element_id, material_id)` in `src/build/elements.gd`. (3) Part 12 (tools/park_graph.gd _pay and _within, pocket_draw_test.gd:204 and the seven tool_sha256 pins) stays in this unit as its own last commit. Compute the new pin in Python from the three TOOL_FILES plus the swarm text, with no Godot run, then confirm with park_graph_test. Split it into C25b only if the Gate wants to keep the heavy park_park_* picks out of this unit's sketch:fast run. Keep active_rack.gd _row; I confirmed tests/active_offers_test.gd:24 and tests/active_rockets_test.gd:16-17 (super._row) override it. After the unit, L26 has 17 keys, and the L26 tree test still holds: `const [fixed] = baseline.L26` then picks active_rack.gd:_row, and the rest of the test works on any non-empty list. Checked at 9971417d3: every alias a moved caller needs is already preloaded or is a listed new preload. No forwarder file is left with an unused preload except odds_readout.gd. The L11, L14, L16 and L20 baselines are unaffected (every new edge points down a layer or stays in one, and each was already reached through the forwarder). No source-text scan, new_world_cost_test PINS entry or w47_h2_heroes_test orbital-word check is tripped by the new preloads.

**What the brief must carry.**
- Add sketches/core-loop/src/build/SEAMS.md to the files the unit may change. In the Build.resolve commit, line 50 changes from `build.resolve(element_id, material_id)` to `Elements.resolve(element_id, material_id)` (`src/build/elements.gd`), with the rest of the sentence kept. If D14 also claims SEAMS.md, say which unit owns this line.
- Name OddsReadout.text as a deletion, citing STRUCTURE-SWEEP.md:540 and hard limit 4 (delete unit). In odds_readout.gd delete both static funcs odds_for and text and both the ItemGen and Parts preloads. In ui_owners_case.gd delete lines 38-41 (`var cid`, the odds_for check, `var odds` and the text check) and the OddsReadout and Parts preloads, and keep ItemGen for line 42.
- Name each test-check deletion explicitly, or the writer must report BLOCKED under hard limit 1: ui_owners_case.gd lines 39 and 41 (each pins only a copy against its owner), and the trailing ` and CampLines.is_won(only_won)` conjunct on camp_scrapbook_test.gd:121. Line 80's three calls become Store.is_won (the alias already in that test). None of these lines comes from PRs 616-625; blame gives 950868387, 6c973c362 and d6d235b02.
- Give the Python recipe for the park pin instead of a Godot step: new tool_sha256 = sha256(bytes of tools/park_graph.gd + bytes of src/world/park/park_graph.gd + bytes of src/world/park/park_placement.gd + utf8 of `["headframe", "sinkhole", Vector3(0, 0, -38), 21.0, 40.0]`). At 9971417d3 this reproduces the committed a25dee3ab15a359d4c590fb9a8756dfec5673e91e43a4308bbb3978952c38af5. Change only tool_sha256 in the seven assets/park/*/graph.json files; bake.json, graph.bin and every other hash stay as they are (bake.json's own tool_sha256 hashes park_bake.gd and park_stamps.gd, which C25 does not touch). park_graph_test, plus each park_park_*_test's 'the graph is fresh' check, confirms the value.
- PR text for covered files: combat.gd (deferred-coverage, weaponcadence-coverage, yardlock-coverage), grapple_mutations.gd (deferred-coverage), build/build.gd (coverage.md run flow AND destructibles-coverage), build/parts.gd (yardlock-coverage). State that the change only deletes copies and points callers at the identical owner function, so no modelled state changes. No coverage page cites any deleted name (git grep over .agents for the 17 names: the only `_pay` hits are destructibles.gd's own, which stays).
- Land after T31 and T32; rebase onto the tip that holds them and confirm the base with git rev-parse before the first write.
- Gate records after landing: clear STRUCTURE-SWEEP.md:540's OddsReadout question, mark LEAD-69 landed, and add the covered-file lines to LEAD-169. Add active_rack.gd _row (a seam that tests override) to LEAD-28's kept list beside the stage_defs statics.
