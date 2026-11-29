# Scope of unit C12, round 41

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C12: combat stops loading boss scripts (COMBAT-15)

**Why.** At 582b1121a the pool row is right: 12 load lines in 6 combat files name `res://src/boss/`, which makes 9 upward L20 pairs. Combat names no boss `class_name` (`BossContract` is the only one, and combat uses it 0 times). Only one cluster can be broken cheaply without adding a layer: the three detector rows in `combat/codex_entries.gd`. They are test-only data, and the fact they name (which script is the Waking's or the Mind's) already lives in `core/worlds.gd` `BOSSES[...]["script"]`. Changing those 3 rows plus about 6 lines in one test removes 2 L20 entries. I checked this on a scratch copy: L20 findings went from 258 to 256, combat->boss pairs from 9 to 7, and L16 stayed at 112. The other 7 pairs either carry real behaviour (the Cannon kit fires the Mind's attack sets through the boss hazard node), or they cannot shrink L20 without moving about 60 to 90 files (hazard.gd, boss_attacks.gd, mind_attacks.gd) or re-exporting constants. The unit is small and low-risk. It is worth landing, or folding into another unit.

**Files it would change.**
- sketches/core-loop/src/combat/codex_entries.gd
- sketches/core-loop/tests/codex_coverage_test.gd
- scripts/sketch-lint.baseline.json

**Searches it ran.**
- git -C probe fetch -q origin (ok)
- git grep -n -P 'res://src/boss/' 582b1121a -- sketches/core-loop/src/combat -> 12 lines in 6 files: cannon_kit.gd:8 (hazard), :10 (mind_attacks); codex_entries.gd:369 (waking.gd), :408, :409 (mind.gd); combat.gd:29 (mind_attacks); mind_hand.gd:5 (boss_model); relic_swaps.gd:9 (hazard), :10 (mind_attacks); ultimate.gd:1048, :1075, :1083 (inline preload of mind_attacks)
- git grep -n -P '^class_name' 582b1121a -- sketches/core-loop/src/boss -> 1 (BossContract); git grep -n -w BossContract 582b1121a -- sketches/core-loop/src/combat -> 0
- git show 582b1121a:scripts/sketch-lint.baseline.json | grep -P 'src/combat/[^"]* -> [^"]*src/boss/' -> 9 L20 keys (baseline lines 579-584, 616, 630-631, 641); the L20 list holds 258 entries; combat/codex_entries.gd is also on the L16 list (line 322) and stays in a loop after the change
- Uses of each load: cannon_kit uses MindAttacks.commit (line 58), Hazard.from_def (66), Hazard.Shape.LANE (130), MindAttacks.LANE_HALF (197, 439, 457, 473), PLATE_HALF_BAND and PLATE_HALF_SPAN (355, 362), FAMILIES (493, 502). relic_swaps.gd:772 uses only maxf(Hazard.MIN_WARN, MindAttacks.LANE_WARN), the mortar shell's warn. combat.gd:901 uses only MindAttacks.BRACE_MULT in _strike_mult, on rows written by cannon_expose. ultimate.gd uses FAMILIES twice and RUSH_HALF_BAND once in _cannon_tech and _cannon_peak. mind_hand.gd:280-380 uses BossModel.load_scene, player_of, hide_primitive, own_clips, loop_clip, blend_for and play. codex_entries.gd uses the three paths only as DETECTORS row strings.
- git grep -n -w DETECTORS 582b1121a -- sketches/core-loop -> the only readers of CombatCodex.DETECTORS are tests/codex_coverage_test.gd:115,116,141,144 and tests/rivet_set_piece_test.gd:1188 (rivet rows only); outside src/ and tests/ the repo has 0 hits (no docs, no node scripts)
- git grep -n -P '"(plate_drop|cannon_old_tune|mind_quiet_gun)"' -> fired by boss/waking.gd:834 and boss/mind.gd:329,331; the entries stay in combat ENTRIES (lines 56, 333-334) and FLAVOUR
- core/worlds.gd BOSSES: waking -> res://src/boss/waking.gd, mind -> res://src/boss/mind.gd (the same paths as the three rows); codex_coverage_test already preloads Worlds (line 10)
- Loader counts for the files that would move in the full fix: git grep -l -F res://src/boss/hazard.gd -> 55 files (12 src, rest tests/tools); boss_attacks.gd -> 11; mind_attacks.gd -> 26; boss_model.gd -> 18. Deps: hazard.gd loads boss_attacks.gd only for flat(); boss_attacks.gd loads only movement/tuning.gd; mind_attacks.gd loads boss/arena.gd (FLOOR_R, used as a default argument 8 times) and boss/boss_rules.gd (CONTACT_KINDS); boss_model.gd loads presentation/bake_look.gd and ink_outline.gd
- mind_hand spawn sites: boss/mind.gd:544, and also world/director.gd:20, park_crown.json:323, park_schema.gd:96 WORLD_ANCIENTS -> it is a combat ancient, so no boss caller exists to hand a model in
- Formal coverage: grep in .agents/skills/scrapkeep-verify-formal for codex_entries -> 0. cannon_kit.gd and combat.gd's _exposed and cannon_expose are modelled by DeferredEffects (deferred-coverage.md:7, 42-45) and cannon_kit also by WeaponCadence (weaponcadence-coverage.md:10, 26), which is one more reason not to touch the left files here
- Scratch check (node lintL20 and lintL16 on a git archive of 582b1121a under the scratchpad c12-scope folder, with the three rows edited): L20 258 -> 256, combat->boss 9 -> 7, L16 112 -> 112
- Overlap: git diff --name-only 582b1121a...<head> for T10, G24, G25, B8, G26 over codex_entries.gd, codex_coverage_test.gd, worlds.gd, sketch-lint.mjs, sketch-lint.baseline.json -> empty for all five
- L6 to L10 (LIGHT_OWNERS, src loading tools, SIM_READS, the player-node place read, HAND_MOVED) cover nothing in the touched files

**Parts.**
- **codex detector rows name the boss, not its script.** In sketches/core-loop/src/combat/codex_entries.gd DETECTORS, replace `"script": "res://src/boss/waking.gd"` with `"boss": "waking"` in the plate_drop row (line 369), and `"script": "res://src/boss/mind.gd"` with `"boss": "mind"` in the cannon_old_tune and mind_quiet_gun rows (lines 408-409). The entries, their order and their FLAVOUR rows stay where they are, so the codex screen is unchanged. This removes the L20 pairs combat/codex_entries.gd -> boss/mind.gd and -> boss/waking.gd.
- **coverage test resolves the boss's script through Worlds.** In sketches/core-loop/tests/codex_coverage_test.gd, add one private helper `_detector_script(row) -> String`. It returns `String(Worlds.BOSSES.get(row["boss"], {}).get("script", ""))` when the row has `boss`, and `String(row.get("script", ""))` otherwise. Call it from `_covered` (it replaces `row["script"]` at line ~117, which would crash on a boss row) and from `_check_combat_detectors` (it replaces `String(row.get("script", ""))` at line ~142). The check itself does not weaken: `_fires` still opens the Mind's or the Waking's source and looks for `discover("<id>"`. Add no comment; the comment at line 21 stays as it is. Do not touch rivet_set_piece_test, which reads rivet rows only.
- **baseline shrinks.** Run `npm run sketch:lint -- --write-baseline`. It drops the 2 L20 keys at scripts/sketch-lint.baseline.json lines 582-583 (258 -> 256 entries). The L16 list keeps combat/codex_entries.gd, because the file stays in a loop. No other list changes.

**Left, with reasons.**
- cannon_kit.gd -> boss/hazard.gd and -> boss/mind_attacks.gd (2 pairs): these carry behaviour. commit_cannon builds the Cannon's hazards with MindAttacks.commit and Hazard.from_def, and also reads Hazard.Shape and five Mind geometry constants. The only fix that adds no layer is moving hazard.gd and boss_attacks.gd down into src/combat (about 60 loader files and 2 .uid moves for -2 entries; plus docs at CONTRACTS.md:473, LEGIBILITY.md:68 and ARCHITECTURE.md:18). Moving mind_attacks.gd as well also needs Arena.FLOOR_R (8 default arguments) and Rules.CONTACT_KINDS resolved, or it would add new upward pairs that the rename rule does not excuse. A hand-in from game.gd would add plumbing into every test that builds the kit. Put this in a separate unit: hazard.gd is the shared warned-ground node, used by combat, world, presentation and boss.
- relic_swaps.gd -> hazard.gd and -> mind_attacks.gd, ultimate.gd -> mind_attacks.gd, combat.gd -> mind_attacks.gd (4 pairs): they read constants only (LANE_WARN with MIN_WARN, FAMILIES, RUSH_HALF_BAND, BRACE_MULT), all for Cannon features. While cannon_kit keeps its loads, combat still depends on the boss, so clearing these four only shuffles lint entries. Every way to clear them breaks a rule: copying the numbers into weapons.gd gives one fact two homes; moving the Mind's tuning into the pilot's weapons.gd moves the boss's numbers into the Cannon's table (BRACE_MULT 9 uses, FAMILIES 13, LANE_WARN 5 to move); re-exporting through cannon_kit widens its interface and hides the dependency from the lint without removing it. Fold them into the hazard move-down unit.
- mind_hand.gd -> boss/boss_model.gd (1 pair): mind_hand is an ancient that the director and the parks spawn, not only the Mind, so nothing in the boss can hand it the model. boss_model.gd loads presentation/bake_look.gd and ink_outline.gd, so moving it down adds combat->presentation pairs, and moving it to presentation still leaves an upward pair from combat. L20 cannot shrink this way.
- ultimate.gd's three inline `preload("res://src/boss/mind_attacks.gd")` calls: they could be one const, but the pair stays the same; that is not this unit's aim.
- Pool and lead records: the Gate writes them. Suggest a lead row for the hazard.gd + boss_attacks.gd move-down.

**Done looks like.** The three DETECTORS rows name `boss` instead of a `res://src/boss/` path. `git grep -n -P 'res://src/boss/' <head> -- sketches/core-loop/src/combat` prints 9 lines in 5 files (cannon_kit, combat, mind_hand, relic_swaps, ultimate). The L20 list holds 256 entries, and the 2 codex_entries keys are gone. codex_coverage_test passes with the boss rows checked against boss/waking.gd and boss/mind.gd sources. Nothing else changes: no comment added, no other row or file edited, no package.json edit, and nothing a player sees or hears.

**Focused tests.**
- sketches/core-loop/tests/codex_coverage_test.gd
- sketches/core-loop/tests/combat_codex_test.gd
- sketches/core-loop/tests/rivet_set_piece_test.gd
- sketches/core-loop/tests/mind_quiet_gun_test.gd
- sketches/core-loop/tests/boss_weak_crew_test.gd
- sketches/core-loop/tests/every_script_compiles_test.gd
- npm run sketch:lint (after --write-baseline)
- one plain `npm run sketch:fast -- --base origin/entropy/gate`; it picks the 13 tests that load combat/codex_entries.gd, among them content_registry users and discovery_skill_bar_test

**Risks.**
- `_covered` indexes `row["script"]` directly. If only `_check_combat_detectors` is changed, a boss row crashes the test at runtime, so both call sites must use the helper.
- A new row shape (`boss` key) in DETECTORS: if a future reader of DETECTORS is not routed through the helper, it would miss the three rows. Today the only readers are the two tests listed.
- This is a small win: 2 of the 9 combat->boss pairs. The Cannon coupling, which is what 'optional-boss isolation' really means for combat, stays until the hazard move-down unit.

**Not settled.**
- Whether the Gate wants the larger hazard.gd + boss_attacks.gd move-down (about 60 files, -2 pairs) in this round or as a later lead. I did not count how many mind_attacks callers omit the radius argument, which decides whether mind_attacks can follow.
- Whether the codex_coverage_test comment at line 21 ('a DETECTORS row naming a script') should be reworded. It stays roughly true, and rule 5 bars adding a comment, so the plan leaves it alone.
- Overlap with this round's candidates: none found. G27 touches other src files; T11 edits comments in tests/support, doubles and unit, and tests/support/content_registry.gd loads codex_entries but is not edited here; G29 is about fast-check timing rows. If G29 or another unit also rewrites scripts/sketch-lint.baseline.json, the Gate regenerates it on merge.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- None of the facts is wrong. I re-ran every search at 582b1121a. `git grep -n -P 'res://src/boss/' 582b1121a -- sketches/core-loop/src/combat` prints 12 lines in 6 files. `git grep -n -P '^class_name' ... src/boss` prints 1, and BossContract appears in combat 0 times. Combat has 0 mentions of `src/boss/` outside `res://` strings. A scratch lint count on all 643 src .gd files at the tip gives L16=112, L20=258 and 9 combat->boss pairs. With the scout's 3-row edit it gives L20=256, 7 pairs and L16=112, and combat/codex_entries.gd stays on the L16 list.
- One point is incomplete rather than wrong. core/worlds.gd already holds the three L20 pairs `core/worlds.gd -> boss/{boss,mind,waking}.gd` (baseline lines 654-656). Moving the fact to Worlds therefore adds no pair, but it does not remove the path from the lower layers. It only removes the copy in combat. The brief should say this so a reviewer does not count it as a full inversion.
- The 'baseline shrinks' part is required, not optional. Once the rows change, lint fails with `BASELINE ... L20 (codex_entries.gd -> boss/mind.gd) no longer offends: remove from baseline`, and the same for waking. I saw this on a full scratch lint. So the baseline edit must go in the same commit.

**Overlap with the unit in flight.**
- None with the five landing heads. For T10, G24, G25, B8 and G26, `git diff --name-only 582b1121a...<head>` matched none of codex, baseline, worlds.gd, sketch-lint, timings or codex_coverage. None of the five heads descends from 582b1121a; the three-dot diff was used.
- None with G27. It touches warden.gd, player_ball.gd, game.gd, core/flow.gd and build/consumables.gd, not codex_entries.gd or worlds.gd.
- None with T11. tests/support/content_registry.gd preloads combat/codex_entries.gd but hashes only ENTRIES (content_registry.gd:63, 93 and 121), not DETECTORS. codex_coverage_test.gd sits in the tests/ root, outside T11's folders.
- G29 may touch scripts/sketch-fast.timings.json and a new check. Neither plan touches that file. If any unit of this round also changes scripts/sketch-lint.baseline.json, the Gate regenerates it on merge.

**The plan the check recommends.** A smaller plan needs no test edit and no new row shape. In sketches/core-loop/src/combat/codex_entries.gd, add one line, `const Worlds := preload("res://src/core/worlds.gd")`. Change the three rows to `"script": Worlds.BOSSES["waking"]["script"]` (plate_drop, line 369) and `"script": Worlds.BOSSES["mind"]["script"]` (cannon_old_tune and mind_quiet_gun, lines 408-409). Then delete the two L20 keys at scripts/sketch-lint.baseline.json lines 582-583.

The load points down (combat -> core), and one combat file already preloads Worlds under that name. No core file loads codex_entries.gd, so no new loop forms. The row shape stays the same, which removes the scout's risk of a future DETECTORS reader missing the boss rows. codex_coverage_test._covered (`row["script"]`), _check_combat_detectors and rivet_set_piece_test:1188 work unchanged. The comment at codex_coverage_test.gd:21 stays true.

What I verified:
- Godot 4.7.2 headless folds `Worlds.BOSSES["mind"]["script"]` inside a const Dictionary to `res://src/boss/mind.gd`. I checked this in a two-script scratch project; the probe printed the path.
- A full `node scripts/sketch-lint.mjs --sketch core-loop` on a scratch git copy of 582b1121a with this edit reports exactly the 2 'no longer offends' baseline findings.
- `--write-baseline` then removes exactly those 2 lines (diff: `582,583d581`). After that the lint passes with L20=256, L16=112, and the word lint unchanged at 3885 strings, W6=27 and W7=1.

This touches 2 files instead of 3 and needs no test change, which also keeps the work clear of hard limit 1 ("a test may change only to call the new owner"). The scout's version also works if the Gate prefers rows that name the boss, but it must change both test call sites.

The 'leave' list is correct: cannon_kit, relic_swaps, ultimate, combat.gd and mind_hand carry behaviour or constants whose fix needs the hazard.gd and boss_attacks.gd move-down. That should be a separate lead.

**What the brief must carry.**
- Base commit: 582b1121a, or the tip after T10, G24, G25, B8 and G26 land. Confirm it with `git rev-parse HEAD`.
- Files: sketches/core-loop/src/combat/codex_entries.gd and scripts/sketch-lint.baseline.json. Under the scout's version, also sketches/core-loop/tests/codex_coverage_test.gd. No other file.
- Take the Worlds-lookup version: one `const Worlds := preload("res://src/core/worlds.gd")` line, and the three rows keep the `script` key with the value `Worlds.BOSSES[<boss>]["script"]`. Under the scout's version, both codex_coverage_test call sites must go through the helper (line 117 `row["script"]` and line 142), or a boss row crashes `_covered`.
- Edit the baseline in the same commit. Lint fails on the 2 stale L20 keys otherwise. Either delete lines 582-583 by hand or run `npm run sketch:lint -- --write-baseline`. Then check that `git diff scripts/sketch-lint.baseline.json` shows only those 2 deleted lines and nothing else.
- Done means `git grep -n -P 'res://src/boss/' HEAD -- sketches/core-loop/src/combat` prints 9 lines in 5 files, and lint passes with L20=256 and L16=112.
- Focused tests, in one sketch:fast call: codex_coverage_test, combat_codex_test (it parses codex_entries.gd's marked blocks through PilotBlocks), rivet_set_piece_test, mind_quiet_gun_test, boss_weak_crew_test, every_script_compiles_test, and the content_registry users (the golden hash covers ENTRIES only and must not move). Then run `npm run sketch:lint -- --base origin/entropy/gate`.
- Add no comment and edit no comment. Leave the snapshot counts in adr/TADR-014-source-layer-order.md (line 38 'combat | ... | 9', line 62 '9 against 14'; it already says 261 against 258 today, and no check reads it) and the combat.md survey lines 252-260 for the Gate's records.
- Say in the pull request that the three paths still live once, in core/worlds.gd (whose own three L20 pairs stay listed). This unit removes combat's copy. It is not an inversion of a real load: codex_entries never loaded those scripts.
- Formal coverage: no scrapkeep-verify-formal page names codex_entries or codex_coverage (0 grep hits), so no model check is needed.
- Suggest a lead row for the separate move-down of hazard.gd and boss_attacks.gd (cannon_kit, relic_swaps, ultimate and combat.gd constants), and for mind_hand's BossModel. The Gate writes the pool and lead records.
