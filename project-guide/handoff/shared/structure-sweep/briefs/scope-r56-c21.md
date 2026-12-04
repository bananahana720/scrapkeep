# Scope of unit C21, round 56

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C21: string reaches into private members in src/combat (first whole slice: the five owners whose fix is a rename inside a few files, or an existing public call, plus the two guard pins lowered)

**Why.** At tip 5cf175c1e the guard in tests/unit/world_reach_ins_case.gd pins 18 string reaches: 17 in src/combat (LEAD-307 says 15, which is out of date) and 1 in bake_warm.gd. PRIVATE_PROBES_LEFT in tests/unit/combat_helper_owners_case.gd pins 8 has_method probes. Seven of the reaches (in five files) and 3 of the probes can be fixed in a few lines each: either the owner already offers a public call (Counter.stagger()), or the target is used in 1 to 3 files with no hash pin, doc citation or K9 overlap. Doing those takes the guard map from 13 files to 8 and the probe list from 8 entries to 5. The remaining reaches each need a rename across 10 to 35 files, a K9 file, a hash-pin key or player data, so they are left with reasons. Nothing a player sees or hears changes: every edit is a rename of a private name to public, or a read that returns the same value.

**Files it would change.**
- sketches/core-loop/src/combat/counter.gd
- sketches/core-loop/src/combat/swatter.gd
- sketches/core-loop/src/combat/flail.gd
- sketches/core-loop/src/combat/gap_net.gd
- sketches/core-loop/src/combat/consumable_runtime.gd
- sketches/core-loop/src/combat/warden_swarm.gd
- sketches/core-loop/src/combat/grapple_mutations.gd
- sketches/core-loop/src/build/item_effects.gd
- sketches/core-loop/src/combat/kest_kit.gd
- sketches/core-loop/tests/unit/world_reach_ins_case.gd
- sketches/core-loop/tests/unit/combat_helper_owners_case.gd (K9 file: only the PRIVATE_PROBES_LEFT constant, written after K9 lands)
- sketches/core-loop/tests/highdraft_roster_test.gd (only if the optional _tear pin is added)

**Searches it ran.**
- Guard pattern STRING_REACH, translated to PCRE, run with git grep -o -P on ${TIP} -- sketches/core-loop/src and counted per file. It printed exactly the pinned map, 18 hits: combat.gd 1, consumable_runtime.gd 1, counter.gd 1, dispatcher.gd 2, flail.gd 4, foreman.gd 1, grapple_mutations.gd 1, kest_kit.gd 2, prop_crew.gd 1, rivet_kit.gd 1, roster_dig.gd 1, warden_swarm.gd 1, presentation/bake_warm.gd 1. That is 17 in src/combat, not 15.
- Without the get lookahead the same grep also hit dictionary reads with a default (c.get("_inert", false) in combat.gd, kest_kit.gd and relic_swaps.gd, and sockets.gd's layout.get("_closure_key", [])). The guard correctly does not count these.
- git grep -n -P "^\s*(static\s+)?(func|var)\s+_NAME\b" for each target. Results: _knocked_speed in enemy.gd:642 (plus a test stub in w45_perf_audit_unit4_test.gd:415); _tear in gap_net.gd:398; _just_struck in counter.gd:383; _stagger in counter.gd:304 (counter.gd:294 already has public func stagger(), whose only line is _stagger()); _end_attack in chaser.gd:453; _clear_telegraph in enemy.gd:545; _held_parts as a var in src/build/item_effects.gd:59; _posture as a var in warden.gd:116; _on_player_hit in combat.gd:4001; _on_slammed in burrower.gd:250 and pit_jaw.gd:209 among 13 definers; static _parts in 35 files.
- git grep 'func cancel_attack|\.cancel_attack\(|"cancel_attack"' found 8 lines, all callers in consumable_runtime.gd (247, 252, 265, 374) and no definer anywhere in src. Those probes are dead branches. This is a new finding for the pool, not for this unit.
- Uses of each target, grep -n -P '(?<![A-Za-z0-9_])NAME(?![A-Za-z0-9_])'. _stagger as Counter's method: counter.gd:213, 295 and 304, swatter.gd:240, flail.gd:103-104; every _stagger in tests is a test's own local helper. _just_struck: counter.gd only (373, 376, 383). _tear: gap_net.gd:321 and 398, consumable_runtime.gd:261-262; the _tear functions in tests are local helpers. _held_parts: item_effects.gd 59, 129, 195, 219, 385 and grapple_mutations.gd:60, with no test use (tree_pick.gd's _held_parts() is a different function). _knocked_speed: about 45 lines in 9 src files (chaser.gd has 8), 10 test files and tools/power_read.gd. _clear_telegraph: about 40 src lines in 19 files (chaser.gd has 3) and 12 test files. combat._on_player_hit: about 20 test lines in 11 files, plus text in tools/attack_sheet_core.gd and tools/matchup_lab.md. _parts: 35 definers and 92 reference lines.
- Hash pins: git grep for '"_?NAME"\s*:\s*"[0-9a-f]{16,}' over the targets found only enemy_burrower_asset_test.gd:18, which pins "_on_slammed". The only counter.gd body pinned by hash is take_damage (enemy_drill_crew_asset_test.gd:15 and 188-194). It contains no renamed name. gap_net, flail, swatter, consumable_runtime, warden_swarm, kest_kit, grapple_mutations and item_effects have no function-hash pins.
- Doc citations of the renamed names: git grep '(?<![A-Za-z0-9_])_(stagger|just_struck|tear|held_parts)(?![A-Za-z0-9_])' -- '*.md' '*.json' '*.tsv' '*.txt' found only two rows in pool.tsv, which are records and not checked citations. In contrast, _on_slammed is cited in code_citations_case.gd:68 (a fixture), in park_pit.json rows 175 and 179, and in design-v3/park/stages/3-park_pit.md.
- Name clashes: no just_struck, held_parts or tear member exists in item_effects.gd, counter.gd, enemy.gd or gap_net.gd. The only uses of the word tear in gap_net.gd are the string last_damage_source = "tear". The only callers of public .stagger() are netcaster.gd 289-297, which probe has_method("stagger") and keep working.
- K9 diff: git diff ${TIP}...adc0322d4 changes 7 files, 31 insertions and 9 deletions. In combat_helper_owners_case.gd it edits CONTACT_DECL, SPECIAL_EMIT and new constants on lines 16-21, and adds checks around lines 162-199. It does not touch PRIVATE_PROBES_LEFT (lines 22-24 at the tip). In prop_crew.gd it changes one line, at 238.
- bmb_seams_case.gd lines 145-160 allow ._rest writers only in dispatcher.gd, flail.gd and foreman.gd. This slice leaves those lines alone.
- pf41_pf42_pf43_dig_test.gd lines 89-124 drive WardenSwarm._step_hoist with a real headframe Warden and read warden._posture.drain_rate_scale. No test passes a stub without _posture.
- consumables_test.gd _check_nitro_siphon (229-257) spawns only boom_tender and jolt_layer. No test reaches the gap_net branch of _step_nitro_siphon (consumable_runtime.gd 255-262).

**Parts.**
- **Counter.stagger: collapse the wrapper (fixes flail.gd:_stagger, one reach and one probe).** In src/combat/counter.gd, delete the wrapper `func stagger() -> void:` / `_stagger()` (lines 294-295) and rename `func _stagger()` (304) to `func stagger()`. Move the callers in the same commit: counter.gd:213 `_stagger()` becomes `stagger()`, swatter.gd:240 `_stagger()` becomes `stagger()`, and flail.gd:103-104 `node.has_method("_stagger")` / `node._stagger()` becomes `node.has_method("stagger")` / `node.stagger()`. No subclass overrides either name. netcaster.gd already calls the public stagger(). The behaviour is the same because the wrapper only forwarded the call.
- **Counter.just_struck (fixes counter.gd, one reach and one probe).** In counter.gd, rename `func _just_struck()` (383) to `just_struck()` and update its callers on 373 and 376. Line 376 becomes `other.has_method("just_struck") and other.just_struck()`. Keep the has_method check: GROUP is Enemy.GROUP (enemy.gd:398), so it also holds enemies that are not counters.
- **GapNet.tear (fixes consumable_runtime.gd, one reach and one probe).** In gap_net.gd, rename `func _tear(net: Dictionary)` (398) to `tear` and update its caller at 321. In consumable_runtime.gd, lines 261-262 become `enemy.has_method("tear")` / `enemy.tear(net)`. No test pins this path, so per work-order step 3 the writer first tries a pin in highdraft_roster_test.gd, which already spawns a gap_net with live nets near (12, 0, 40), lines 271 and 309: drive the nitro-siphon rip on that net and check that `torn` rises, and see it pass on unchanged code. If that cannot be made to pass on the old code in one short try, the writer reports it and relies on the grep check in the done criteria.
- **warden_swarm.gd posture read (one reach).** In _step_hoist, line 129 `if warden.get("_posture") != null:` becomes `if warden._posture != null:`. This is a warden* file, so warden_reach_ins_case already allows direct private reads here, and line 132 already writes `warden._posture.drain_rate_scale`. The swarm driver is only stepped with a real Warden (warden.gd mount_driver), which declares `var _posture: BossPosture`, so the value read is the same.
- **ItemEffects.held_parts (fixes grapple_mutations.gd, one reach).** In src/build/item_effects.gd, rename `var _held_parts` to `held_parts` on lines 59, 129, 195, 219 and 385. In grapple_mutations.gd:60, `fx.get("_held_parts") != ctx.run.parts` becomes `fx.held_parts != ctx.run.parts`. This is chosen over adding a `sync(held)` method: it adds no function, and ItemEffects already keeps its derived state as public vars (vault_charges, pike, verbs, grapple_mutations). No test or tool reads _held_parts, and fx is only ItemEffects (it is guarded by has_method("active_grapple_mutations"), and no stub defines that method).
- **kest_kit.gd dictionary reads that the guard miscounts (two reaches).** Lines 200 and 535 read the cable charge Dictionary with `c.get("_body")` / `charge.get("_body")`. These are dictionary keys, not private members, and the guard cannot tell them apart. Change them to `c["_body"]` / `charge["_body"]`, the same form line 183 already uses (`cable["_body"]`). This is safe because _cable() (163-167) is the only writer of both `_cable` and `_body` and sets them together. Line 535 sits behind `charge.get("_cable", false) and`, which short-circuits. sticky.take returns the same dictionary. This part changes no behaviour. Drop it only if the reviewer prefers the guard map to keep listing dictionary false positives.
- **Lower the two pins.** In tests/unit/world_reach_ins_case.gd, set the map to {combat.gd: 1, dispatcher.gd: 2, flail.gd: 3, foreman.gd: 1, prop_crew.gd: 1, rivet_kit.gd: 1, roster_dig.gd: 1, presentation/bake_warm.gd: 1}. Keep the planted fixture strings, including node.call('_tear'). After K9 lands, set PRIVATE_PROBES_LEFT in tests/unit/combat_helper_owners_case.gd to ["combat.gd:_knocked_speed", "flail.gd:_clear_telegraph", "flail.gd:_end_attack", "rivet_kit.gd:_on_slammed", "roster_dig.gd:_parts"]. That is the constant's lines only; K9's lines are adjacent but untouched. Each commit lowers the counts for the reaches it removes, so the guards stay green at every commit. tests/unit/warden_reach_ins_case.gd REACH_LEFT does not change (combat.gd _knocked_speed and flail.gd _clear_telegraph stay).

**Left, with reasons.**
- combat.gd:3898 has_method("_knocked_speed"). Making Enemy._knocked_speed public moves about 45 lines in 9 src files: chaser.gd has 8 of them and is a K9 file, and the others are ballast_heavy, counter, dispatcher, enemy, foreman and swarm_remnant. It also moves 10 test files and tools/power_read.gd, and renames the stub in w45_perf_audit_unit4_test.gd:415. That stub is load-bearing: the check 'duck-typed carrier still pins victim' (lines 524-525) needs the probe. This is a unit of its own after K9.
- flail.gd _end_attack probe. This is Chaser's private method. A rename moves 8 lines in chaser.gd (a K9 file, so more than one line there), plus enemy_body_cues_test.gd:90, w45_perf_cpu_unit2_test.gd:117, windup_rows_test.gd:128 and 2 DESIGN-NOTES mentions. A small follow-up can take it once K9 has landed.
- flail.gd _clear_telegraph probe. This is Enemy's private method, with about 40 src lines in 19 files (3 in chaser.gd, a K9 file) and 12 test files. It is also pinned in warden_reach_ins_case REACH_LEFT. Too wide for this slice.
- The `_rest` reaches: dispatcher.gd 447 and 466, foreman.gd:346, flail.gd:180. `_rest` is a separate private var in chaser (K9), counter, silt_boil and swarm, with about 150 test references. The public route would be a prime_attack() on Chaser, which means more than one line in a K9 file. bmb_seams_case also pins these three files as the allowed ._rest writers (T24 touches that test).
- prop_crew.gd:268 Callable(fleet.combat, "_on_player_hit"). The change in this K9 file would be one line, but making combat._on_player_hit public moves combat.gd 294, 569, 571, 4001 and 4048, about 20 lines in 11 test files, and tools text. Emitting the crew's own hit_player instead would also set combat._hit_attack (combat.gd:568), which changes what the hit is attributed to.
- rivet_kit.gd:1457 has_method("_on_slammed"). This targets the slammed-signal handlers of burrower and pit_jaw. A rename re-keys the hash pin in enemy_burrower_asset_test.gd:18, breaks the code_citations_case.gd:68 fixture, and changes the 'counter' text in park_pit.json rows 175 and 179 and in 3-park_pit.md.
- roster_dig.gd:63 _parts probe and bake_warm.gd:329 item.call("_parts") (LEAD-270). These rename a static in 35 definers with 92 reference lines. That is its own unit, already planned for after K9.
- New finding for the pool, not this unit: consumable_runtime.gd 247-248, 252-253, 265-266 and 374-375 probe has_method("cancel_attack"), and nothing in src defines cancel_attack, so those branches never run. Adding a definer would change gameplay, and deleting the branches is a delete-unit call. Report it as a delete candidate or a lead.

**Done looks like.** git grep -n -P '(?<![A-Za-z0-9_])_(stagger|just_struck|tear|held_parts)(?![A-Za-z0-9_])' -- sketches/core-loop/src prints nothing: the item_effects and gap_net names are gone, and the test-local helpers in tests/ are untouched. Counter has a single `func stagger()` and no wrapper. world_reach_ins_case's map lists 8 files with the counts above, and PRIVATE_PROBES_LEFT lists 5 entries. Both guards and warden_reach_ins_case pass. No test expected value changes, apart from those two pins and the optional new tear check. One plain `npm run sketch:fast -- --base origin/entropy/gate` and `npm run sketch:lint` are green, and the PR text records which fix was chosen over which alternative for each part.

**Focused tests.**
- tests/unit_suite_test.gd (runs tests/unit/world_reach_ins_case.gd, combat_helper_owners_case.gd, warden_reach_ins_case.gd, bmb_seams_case.gd)
- tests/pack_stagger_test.gd
- tests/w47_e2_swatter_boom_tender_netcaster_jolt_layer_test.gd
- tests/grapple_muts_test.gd
- tests/highdraft_roster_test.gd
- tests/highdraft_combat_test.gd
- tests/consumables_test.gd
- tests/pf41_pf42_pf43_dig_test.gd
- tests/warden_swarm_test.gd
- tests/posture_bands_swarm_test.gd
- tests/kest_kit_test.gd
- tests/kest_set_piece_test.gd
- tests/weapon_driver_test.gd
- tests/w47_h2_heroes_test.gd
- tests/enemy_drill_crew_asset_test.gd
- tests/enemy_catch_trap_asset_test.gd

**Risks.**
- No test reaches the gap_net branch of the nitro-siphon rip (consumable_runtime.gd 255-262). A mismatched rename there (has_method("tear") against a def still named _tear) would fail silently as a no-op. The optional pin or the done-criteria grep must cover it.
- Making `_held_parts` a public var on ItemEffects lets any caller write to it. That fits the module's existing public-var style, but a reviewer may prefer a read-only call. The alternative, `func sync(held)` holding the 'refresh if changed' check, adds one function.
- combat_helper_owners_case.gd is a K9 file. The writer must base on the tip after K9 merges and edit only the PRIVATE_PROBES_LEFT constant, which sits directly under K9's new constants.
- sketch-lint baselines L16 (counter.gd, gap_net.gd) and L11 (kest_kit.gd) are file-keyed. A rename should not move them, but `npm run sketch:lint` must confirm it.

**Not settled.**
- Overlap with other candidates: there is no file overlap with D11, C19, T24, T25 or C20. T24 edits tests/unit/bmb_seams_case.gd, whose `._rest` allow-list names flail.gd, dispatcher.gd and foreman.gd, but this slice leaves those lines alone. K9 must land first, and C21 can land in any order with the rest.
- Whether a nitro-siphon rip on a live gap_net can be driven in highdraft_roster_test without more set-up: _step_nitro_siphon reads ctx.player and the ball position, and gap nets only form at island rims. I did not run Godot to check.
- Which existing test, if any, covers counter._on_missed (the flinch on a nearby miss that uses _just_struck). I did not find one by grep. The rename stays inside counter.gd, so a grep shows whether every line moved.
- LEAD-307's figure of 15 is out of date: the tip has 17 in src/combat. The Gate should correct the pool rows for LEAD-307 and LEAD-198 when it records this slice. The writer does not edit pool.tsv.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- sketches/core-loop/tests/enemy_swatter_asset_test.gd:14 BASE_NONVISUAL pins every nonvisual line of src/combat/swatter.gd outside _build_tool, including the escaped text `\t_stagger()\n\tstun_left = maxf(stun_left, SKY_STUN_S)`. Line 203 checks `_nonvisual(source) == BASE_NONVISUAL` ('source-boundary'). swatter.gd:240 sits after `func _commit(` (line 109), so it falls inside the pinned region. The plan renames swatter.gd:240 `_stagger()` to `stagger()`, which fails this test. sketch:fast picks the test because it names swatter.gd through `const SOURCE`. The scope's grep missed it because `(?<![A-Za-z0-9_])_stagger` does not match `\t_stagger`: inside the string literal the character before `_stagger` is the letter t. I found it with `git grep -n -o -P '.{30}\\t_(stagger|just_struck|tear|held_parts).{20}' TIP -- sketches/core-loop/tests`, which gave 1 hit.
- sketches/core-loop/src/ui/tree_pick.gd:157 and 184 define and call a different `_held_parts()`. The scope noted this, but its done criterion's grep runs over all of sketches/core-loop/src and would print these 2 lines, so as written it can never be met.

**Claims in the scope that are wrong.**
- The scope says swatter has no function-hash pins. That is true, but swatter.gd has a stricter pin: enemy_swatter_asset_test.gd compares its whole nonvisual source against BASE_NONVISUAL, as described above. So the Counter.stagger part breaks a test unless that pinned string changes too, and changing it is the kind of expected-value edit that hard limit 1 forbids unless the brief explicitly allows it.
- Done criterion: `git grep -n -P '(?<![A-Za-z0-9_])_(stagger|just_struck|tear|held_parts)(?![A-Za-z0-9_])' -- sketches/core-loop/src prints nothing` is false. It prints tree_pick.gd:157 and 184 (src/ui `_held_parts()`). If the flail-only stagger fix below is taken, it also prints counter.gd's private `_stagger`. Scope the grep to src/combat and src/build, and drop `_stagger` from it if the wrapper stays.
- The scope does not say that gap_net.gd itself `extends "res://src/combat/counter.gd"` (line 1). This harms nothing, since no subclass defines or overrides `_stagger`, `stagger`, `_just_struck` or `_tear`, but the brief should state it so a reviewer does not look for an override.

**Overlap with the unit in flight.**
- K9 (PR 1489, adc0322d4) edits tests/unit/combat_helper_owners_case.gd lines 16-21, the lines just above PRIVATE_PROBES_LEFT (22-24), and does not change the constant itself (checked with git diff TIP...adc0322d4). The writer must base on the tip after K9 lands and edit only lines 22-24. None of the other C21 files (counter, swatter, flail, gap_net, consumable_runtime, warden_swarm, grapple_mutations, item_effects, kest_kit, world_reach_ins_case) is a K9 file.
- There is no file overlap with D11, C19, T24 (bmb_seams_case.gd: its WARDEN_REACH pins only the charge fields, not _posture, and its ._rest allow-list is untouched here), T25 or C20. K9 lands first, and C21 can land in any order with the rest.

**The plan the check recommends.** For the flail `_stagger` probe, use the public call Counter already has instead of collapsing the wrapper. In flail.gd:103-104, `node.has_method("_stagger")` / `node._stagger()` becomes `node.has_method("stagger")` / `node.stagger()`. That is two lines in one file. counter.gd:213/294-295/304 and swatter.gd:240 stay unchanged, so enemy_swatter_asset_test's BASE_NONVISUAL is untouched. The behaviour is the same: only counter.gd defines either name, and `stagger()` only calls `_stagger()`. I checked with `git grep -n -P 'func\s+_?stagger\b'`, which finds counter.gd:294 and 304 only. netcaster.gd:289-298 already probes the public name. This removes the same reach and probe, and the guard counts do not change.

Only if the Gate wants the wrapper gone (3 fewer lines) should the brief explicitly allow a one-token edit inside BASE_NONVISUAL in tests/enemy_swatter_asset_test.gd (`\t_stagger()` to `\tstagger()`), recorded in the PR as a rename follow-up, not a new expected value, and add that test to the focused list. Without that permission the collapse is BLOCKED under hard limit 1.

The rest of the scope holds as I re-checked it:
- The STRING_REACH pattern, run with `git grep -P -f pattern` over src, gave the pinned 18 hits exactly, and the post-slice map {combat 1, dispatcher 2, flail 3, foreman 1, prop_crew 1, rivet_kit 1, roster_dig 1, bake_warm 1} is right.
- `_just_struck` and `_tear` appear only in the files the scope names.
- The `_held_parts` var is used only in item_effects.gd and grapple_mutations.gd:60.
- kest_kit's `cable` dictionary always gets `_body` with `_cable` (lines 159-167, the only `"_cable"` writer). Sticky.take returns the same dictionary, so `c["_body"]` and `charge["_body"]` read the same value.
- Warden declares `var _posture: BossPosture` (warden.gd:116), and the swarm driver is stepped only by Warden.
- No get_property_list or snapshot walks ItemEffects, so making `held_parts` public changes no dump.
- No sketch-lint rule keys on these names. L16 is the script-cycle rule.

**What the brief must carry.**
- State the swatter source pin by name: tests/enemy_swatter_asset_test.gd:14 BASE_NONVISUAL holds `\t_stagger()` from swatter.gd:240. Default to the flail-only fix (`node.has_method("stagger")` / `node.stagger()`) and leave counter.gd's `_stagger` and its wrapper as they are. Collapse the wrapper only if the brief explicitly allows the one-token re-pin, and then add enemy_swatter_asset_test.gd to the focused tests.
- Correct the done grep to `git grep -n -P '(?<![A-Za-z0-9_])_(just_struck|tear|held_parts)(?![A-Za-z0-9_])' -- sketches/core-loop/src/combat sketches/core-loop/src/build` (it must print nothing), plus `git grep -n -P 'has_method\("_stagger"|\._stagger\(' -- sketches/core-loop/src/combat/flail.gd` (it must print nothing). Say that tree_pick.gd's `_held_parts()` is a different function and stays.
- Tell the writer to grep tests for escaped source text (`\\t_name`) as well as the lookbehind form before any rename, because source pins store code as escaped string literals that a `(?<![A-Za-z0-9_])` lookbehind misses.
- The writer bases on the tip after K9 merges, confirms that base with `git rev-parse HEAD`, and in combat_helper_owners_case.gd edits only PRIVATE_PROBES_LEFT (sorted). The constant becomes ["combat.gd:_knocked_speed", "flail.gd:_clear_telegraph", "flail.gd:_end_attack", "rivet_kit.gd:_on_slammed", "roster_dig.gd:_parts"]. The `"enemy.has_method( \"_stagger\")"` planted string at line 225 stays.
- Add tests/netcaster-related coverage to the focused list (w47_e2_swatter_boom_tender_netcaster_jolt_layer_test.gd is already listed) and enemy_swatter_asset_test.gd. Even with the flail-only fix, it confirms swatter.gd was left alone.
- Record the cancel_attack finding as a new pool lead or delete candidate: consumable_runtime.gd 247-248, 252-253, 265-266 and 374-375 probe a method that nothing in src defines. Not this unit.
- The Gate corrects LEAD-307's count of 15; the tip has 17 in src/combat. The writer does not edit pool.tsv.
