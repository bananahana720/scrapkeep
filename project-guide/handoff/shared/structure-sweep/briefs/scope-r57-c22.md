# Scope of unit C22, round 57

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C22: delete the dead cancel_attack probes (LEAD-348) and clear the private combat reaches left in LEAD-307: _end_attack, _clear_telegraph, _knocked_speed and _on_player_hit. _rest and _on_slammed are left, with reasons, and _parts belongs to C23.

**Why.** LEAD-348 is confirmed. Nothing in the tree defines `cancel_attack`, and nothing in its history ever did: `git log -S 'func cancel_attack' 80ed26881 -- sketches/core-loop` printed nothing, and `-S cancel_attack` over src/combat shows only f404e54ed, b76713a82 and 5843ca579, which add or move the probes and flail's own `_cancel_attack`. So all four `has_method("cancel_attack")` probes in consumable_runtime.gd are always false and can be deleted without changing behaviour.

Of LEAD-307's ten remaining string reaches (world_reach_ins_case pins combat 1, dispatcher 2, flail 3, foreman 1, prop_crew 1, rivet_kit 1, roster_dig 1):
- Six clear cheaply: flail's 2 probes, combat's `_knocked_speed`, prop_crew's `_on_player_hit`, and flail's direct `node._end_attack(0)` / `node._clear_telegraph()` calls.
- `_parts` (roster_dig) is C23's.
- The four `_rest` reaches and rivet_kit's `_on_slammed` probe cost far more than they return. They are left; reasons are in `leave`.

The searches I ran (`git grep -n -P` at 80ed26881 unless noted):
- `cancel_attack` over the tree: 8 lines in consumable_runtime.gd (247/248, 252/253, 265/266, 374/375), flail.gd:89 and :101 (its own static `_cancel_attack`), and pool.tsv. No definer anywhere, including tests.
- The STRING_REACH pattern over sketches/core-loop/src: combat.gd:3898, dispatcher.gd:447/466, flail.gd:105/108/180, foreman.gd:346, prop_crew.gd:269, rivet_kit.gd:1457, roster_dig.gd:63, bake_warm.gd:329. git grep also matched dictionary `.get("_x", default)` lines that SourceScan's lookahead excludes.
- Definers:
  - `_knocked_speed`: enemy.gd:642 and one test stand-in, `_DuckCarrier` in w45_perf_audit_unit4_test.gd:415.
  - `_end_attack`: chaser.gd:454 only.
  - `_clear_telegraph`: enemy.gd:545 only.
  - `stagger`: counter.gd:294 only.
  - `_on_player_hit` on Combat: combat.gd:4001. The others are separate handlers in audio, juice, run_moments, orbital_satellites, bot_driver and first_15_probe.
  - `_on_slammed`: burrower.gd:250 and pit_jaw.gd:209, plus 9 unrelated handlers.
  - `_rest`: chaser, counter, silt_boil and swarm. The last two extend RefCounted.
- Callers, as `git grep -c -w <name>`:
  - `_knocked_speed`: 8 src files, 28 hits; tools/power_read.gd 3; 9 test files plus 2 ratchet cases.
  - `_on_player_hit` on Combat: combat.gd 5, prop_crew.gd 1, 11 test files with 19 lines.
  - `_end_attack`: chaser 7, flail 2, 3 tests.
  - `_clear_telegraph`: 18 src files, which is why I don't rename it.
- Name clashes: `knocked_speed`, `hurt_player` and `drop_attack` appear nowhere in sketches/core-loop.
- Source-hash pins: only enemy_swarm_remnant_asset_test.gd's BASE_LOGIC_SHA covers a renamed site (swarm_remnant.gd:146 sits before `func _build_body()`). I reproduced the old pin b266145686845d5d9e2f2c7e0e5b99b3be24615371a6b48c6c6c5cfcc27ec3d9 with a Node script on a scratch copy. The same text with `_knocked_speed` changed to `knocked_speed` hashes to 15f97acedacfe8993933040da1a1abc7db4d88bab20d8b7a5f4851c5737e8449.
- Other hash pins that read touched files hash text this plan leaves alone: drill_crew (Counter.take_damage, which has no renamed name), miniboss (Enemy._fill), catch_trap (its own file), and attack_facts (runtime timeline only).
- The re-pin has precedent: units C5 and G23 re-pinned source hashes when only structure changed.

Overlaps:
- None with T25: tree_bot_test, seed_replay_test, sketch-fast.mjs and selection-mutation.test.mjs are untouched.
- C23 shares two files at the line level: tests/unit/combat_helper_owners_case.gd (PRIVATE_PROBES_LEFT) and tests/unit/world_reach_ins_case.gd (the reach-count dict). Either can land first and the other rebases with a trivial conflict. I'd land C23 first because it is smaller.
- D12 may also edit tools/attack_sheet_core.gd:502, which holds a "(combat.gd `_on_player_hit`)" pointer in generated Markdown text. Land C22 first, or have D12 skip that line.
- G46 may edit the same tests/unit ratchet files; I could not settle that from its title alone.
- None with T28: no touched test starts with "a".
- None with G45 or T27 that I could see.

**Files it would change.**
- sketches/core-loop/src/combat/consumable_runtime.gd
- sketches/core-loop/src/combat/flail.gd
- sketches/core-loop/src/combat/enemy.gd
- sketches/core-loop/src/combat/counter.gd
- sketches/core-loop/src/combat/chaser.gd
- sketches/core-loop/src/combat/combat.gd
- sketches/core-loop/src/combat/dispatcher.gd
- sketches/core-loop/src/combat/foreman.gd
- sketches/core-loop/src/combat/ballast_heavy.gd
- sketches/core-loop/src/combat/swarm_remnant.gd
- sketches/core-loop/src/combat/prop_crew.gd
- sketches/core-loop/tools/power_read.gd
- sketches/core-loop/tools/attack_sheet_core.gd
- sketches/core-loop/tools/matchup_lab.md
- sketches/core-loop/tests/unit/combat_helper_owners_case.gd
- sketches/core-loop/tests/unit/warden_reach_ins_case.gd
- sketches/core-loop/tests/unit/world_reach_ins_case.gd
- sketches/core-loop/tests/enemy_swarm_remnant_asset_test.gd
- sketches/core-loop/tests/w45_perf_audit_unit4_test.gd
- sketches/core-loop/tests/combat_knockback_test.gd
- sketches/core-loop/tests/companion_ram_test.gd
- sketches/core-loop/tests/crew_stride_test.gd
- sketches/core-loop/tests/destructibles_combat_test.gd
- sketches/core-loop/tests/knockback_feel_test.gd
- sketches/core-loop/tests/pack_stagger_test.gd
- sketches/core-loop/tests/weapon_cadence_test.gd
- sketches/core-loop/tests/challenge_dials_brindle_test.gd
- sketches/core-loop/tests/challenge_dials_stage_test.gd
- sketches/core-loop/tests/char_combat_test.gd
- sketches/core-loop/tests/consumables_test.gd
- sketches/core-loop/tests/escape_corridor_test.gd
- sketches/core-loop/tests/telegraph_timing_reactor_test.gd
- sketches/core-loop/tests/ultimate_set_piece_test.gd
- sketches/core-loop/tests/w47_h2_heroes_test.gd
- sketches/core-loop/tests/warden_bodies_test.gd
- sketches/core-loop/tests/warden_hook_test.gd
- sketches/core-loop/tests/warden_reactor_test.gd
- sketches/core-loop/tests/kite_dive_stack_test.gd
- sketches/core-loop/tests/pole_flail_grip_test.gd (or a new tests/unit case) for the pin of the flail cancel

**Searches it ran.**
- git grep -n -P 'cancel_attack' 80ed26881 -- . : 8 lines in src/combat/consumable_runtime.gd (247,248,252,253,265,266,374,375), flail.gd:89 and :101 (`_cancel_attack`, flail's own static), pool.tsv:567. No definer.
- git log --oneline -S 'func cancel_attack' 80ed26881 -- sketches/core-loop : no output (never defined). git log -S 'cancel_attack' on src/combat : f404e54ed, b76713a82, 5843ca579 only.
- git grep -n -P '<the STRING_REACH regex from world_reach_ins_case.gd>' 80ed26881 -- sketches/core-loop/src : the 10 combat reaches pinned by the guard (combat 1, dispatcher 2, flail 3, foreman 1, prop_crew 1, rivet_kit 1, roster_dig 1), bake_warm 1, plus dictionary .get("_x", default) lines that SourceScan's lookahead excludes.
- git grep -n -P '(func|var|const)\s+(_knocked_speed|_end_attack|_clear_telegraph|_rest|_on_player_hit|_on_slammed)\b' 80ed26881 -- sketches/core-loop : _knocked_speed enemy.gd:642 plus test stand-in; _end_attack chaser.gd:454; _clear_telegraph enemy.gd:545; _rest chaser/counter/silt_boil/swarm in combat (plus unrelated members in presentation, world and tests); Combat._on_player_hit combat.gd:4001; _on_slammed burrower.gd:250, pit_jaw.gd:209 and 9 unrelated handlers.
- git grep -c -w _knocked_speed 80ed26881 -- sketches/core-loop : enemy 9, chaser 8, counter 5, combat 2, dispatcher 1, foreman 1, ballast_heavy 1, swarm_remnant 1; tools/power_read 3; tests: combat_knockback 1, companion_ram 1, crew_stride 2, destructibles_combat 2, knockback_feel 4, pack_stagger 2, w45_perf_audit_unit4 3, weapon_cadence 2, combat_helper_owners_case 1, warden_reach_ins_case 1.
- git grep -n -w _on_player_hit 80ed26881 -- src/combat/combat.gd src/combat/prop_crew.gd tests tools : combat.gd 294, 569, 571, 4001, 4048; prop_crew.gd:269; tests: 19 call lines in 11 files (challenge_dials_brindle 1, challenge_dials_stage 2, char_combat 3, consumables 2, escape_corridor 1 via ctx.spawner, telegraph_timing_reactor 1, ultimate_set_piece 2, w47_h2_heroes 4, warden_bodies 1, warden_hook 1, warden_reactor 1); kite_dive_stack_test.gd:11 comment; tools/attack_sheet_core.gd:502 text; tools/matchup_lab.md:39 text. brindle_rim_throw_test, bot_driver and first_15_probe have their own handlers (leave).
- git grep -n -P '\b(knocked_speed|drop_attack|hurt_player)\b' 80ed26881 -- sketches/core-loop : no hits (no name clash).
- git grep -n -P '^\s*(var|@export var)\s+(recover_left|stun_left)\b|^enum Phase' -- src/combat : Phase { ROAM, WARN, LIVE } (ROAM == 0) in counter.gd:10; stun_left and recover_left on counter; recover_left also on lobber and swarm.
- git grep -l -P '^extends "res://src/combat/chaser.gd"' -- src : none. Counter has 29 subclasses (burrower, pit_jaw, prop_crew, dispatcher, ...). Miniboss, rogue, warden, foreman and lobber extend enemy.gd. swarm.gd and silt_boil.gd extend RefCounted.
- git grep -l -P 'sha256_text|md5_text' -- tests tools, then filtered to tests that read a touched file: attack_facts_enemy (runtime timeline only), enemy_burrower_asset (burrower _on_slammed pinned by name), enemy_catch_trap_asset (own file), enemy_drill_crew_asset (Counter.take_damage, no renamed name), enemy_miniboss_asset (Enemy._fill), enemy_swarm_remnant_asset (whole logic before _build_body, includes swarm_remnant.gd:146 _knocked_speed), trace_readonly (runtime).
- Node sha256 on a scratch copy of swarm_remnant.gd: old b266145686845d5d9e2f2c7e0e5b99b3be24615371a6b48c6c6c5cfcc27ec3d9 (matches the pin); after the rename 15f97acedacfe8993933040da1a1abc7db4d88bab20d8b7a5f4851c5737e8449.
- git grep -n -P '"[^"\n]*(_knocked_speed|_on_slammed|_on_player_hit|_clear_telegraph|_end_attack|cancel_attack)' -- src tests tools : the probes above; the ratchet lists; the burrower GAMEPLAY key; code_citations_case.gd:69 plants '(burrower.gd _on_slammed)' as a real citation; park_pit.json:175,179 and 3-park_pit.md:161,588 cite burrower.gd _on_slammed.
- git grep -n -P 'stagger|WINDUP|LUNGE|telegraph|phase|_take\(' -- tests/flail_swing_test.gd tests/pole_flail_grip_test.gd tests/grapple_muts_test.gd : no output, so no existing test covers the flail grab cancelling an attack.
- scripts/ci/dated-records.json : DESIGN-NOTES.md is a log record (do not edit; its _end_attack, _clear_telegraph and _on_player_hit mentions stay); matchup_lab.md and attack_sheet_core.gd are not listed.

**Parts.**
- **1. LEAD-348: delete the dead cancel_attack probes (one commit).** In src/combat/consumable_runtime.gd (the nitro-siphon rip loop and _fire_foreman_memo):
- Delete the two-line `if enemy.has_method("cancel_attack"): enemy.cancel_attack()` pairs at 247-248 (boom_tender branch), 252-253 (jolt_layer branch) and 374-375 (foreman memo loop).
- Delete the whole `elif kind == "netcaster":` branch at 264-267. Its only condition ends `and enemy.has_method("cancel_attack")`, so the branch never runs and its `ripped += 1` never counted. `distance_to` has no side effect.

Behaviour is unchanged because no object has ever defined cancel_attack (git history above). For Andrew's park list, not for this unit: Nitro Siphon never rips a netcaster and never cancels a boom tender's or jolt layer's attack, and Foreman Memo never cancels attacks. If he wants that, it is a design change.
- **2. Flail grab: the enemy owns how it drops its attack (pin first, then one commit).** Pin first. Add checks, in tests/pole_flail_grip_test.gd or a new tests/unit/*_case.gd that unit_suite_test picks up, that call `Flail._cancel_attack(node)` on the unchanged code:
- (a) a Counter in phase WARN gains one stagger;
- (b) a Chaser in WINDUP, LUNGE or CALL goes back to State.CHASE and gets `_rest` set;
- (c) a Chaser in CHASE and a Counter in ROAM only lose their telegraph;
- (d) a bare Node3D is left alone.
See them pass. Then refactor:
- enemy.gd, beside `_clear_telegraph` (545): `func drop_attack() -> void: _clear_telegraph()`.
- counter.gd, beside `stagger()` (294): override that calls `stagger()` when `phase != Phase.ROAM`, else `super()`.
- chaser.gd, beside `_end_attack` (454): override that calls `_end_attack(State.CHASE)` when `state in [State.WINDUP, State.LUNGE, State.CALL]`, else `super()`.
- flail.gd `_take`: replace `_cancel_attack(node)` (line 89) with `if node.has_method("drop_attack"): node.drop_attack()`, and delete `static func _cancel_attack` (101-109).
- Change the pin checks to call `node.drop_attack()`, the new owner.

Why it is exact: `stagger` is defined only on Counter, `_end_attack` only on Chaser (no script extends chaser.gd), and `_clear_telegraph` only on EnemyBase. Phase.ROAM is 0, and Chaser's state_name() "call" is State.CALL (4). Nodes that are not EnemyBase match no branch today, so they stay a no-op.

I chose this over renaming `_end_attack` and `_clear_telegraph` to public names. `_clear_telegraph` is called from 18 src files and 10 tests, and the rename would keep flail's duck-typing. I avoided the name `cancel_attack` so the probes deleted in part 1 do not look as if they were wired up.

Guards:
- combat_helper_owners_case.gd: PRIVATE_PROBES_LEFT drops "flail.gd:_clear_telegraph" and "flail.gd:_end_attack".
- warden_reach_ins_case.gd: REACH_LEFT drops the flail.gd entry.
- world_reach_ins_case.gd: flail.gd 3 -> 1 (the `_rest` read stays).
- **3. _knocked_speed becomes public knocked_speed (one commit).** Rename the method in enemy.gd:642 and every caller in one commit:
- src (28 hits): enemy.gd 9, chaser.gd 8, counter.gd 5, combat.gd 2 (3898 becomes `carrier is EnemyBase or carrier.has_method("knocked_speed")`, 3900 `carrier.knocked_speed()`), dispatcher.gd:267, foreman.gd:246, ballast_heavy.gd:116, swarm_remnant.gd:146.
- tools/power_read.gd 136, 150, 154.
- tests: combat_knockback, companion_ram, crew_stride, destructibles_combat, knockback_feel, pack_stagger, weapon_cadence, and w45_perf_audit_unit4 (the `_DuckCarrier.knocked_speed` stand-in at 415 and the checks at 490/492).

Keep the `has_method` duck-typing: the check "combat _pin_step: duck-typed carrier still pins victim" pins it.

Re-pin BASE_LOGIC_SHA in tests/enemy_swarm_remnant_asset_test.gd from b266145686845d5d9e2f2c7e0e5b99b3be24615371a6b48c6c6c5cfcc27ec3d9 to 15f97acedacfe8993933040da1a1abc7db4d88bab20d8b7a5f4851c5737e8449 (computed above), and say in the PR text that only the rename moved it. Precedent: C5, G23.

Guards:
- combat_helper_owners_case.gd: PRIVATE_PROBES_LEFT drops "combat.gd:_knocked_speed".
- warden_reach_ins_case.gd: REACH_LEFT drops the combat.gd entry, leaving only tarn_claw.gd ["_knock"].
- world_reach_ins_case.gd: drops the combat.gd key.

I chose the rename over a public wrapper because a wrapper adds a layer.
- **4. Combat._on_player_hit becomes public hurt_player (one commit).** Rename the method in combat.gd (4001) and its four internal uses (294, 569, 571, 4048).

prop_crew.gd:269 becomes `ball_hit = fleet.combat.hurt_player.bind(ROOF_BALL_DAMAGE, ROOF_SHOVE, kind)`.

Tests, 19 lines: challenge_dials_brindle, challenge_dials_stage, char_combat, consumables, escape_corridor (through ctx.spawner, which is Combat), telegraph_timing_reactor, ultimate_set_piece, w47_h2_heroes, warden_bodies, warden_hook, warden_reactor.

Also update the text pointers in tools/attack_sheet_core.gd:502 and tools/matchup_lab.md:39. The name in kite_dive_stack_test.gd:11 is in an existing comment: either change it in place and tell the coordinator the line is an edited comment, not an added one, or leave it for T28 or D12.

Leave alone: the other `_on_player_hit` handlers (audio, juice, run_moments, orbital_satellites, bot_driver, first_15_probe, brindle_rim_throw_test), sound_twins.gd's "fn" rows (they name juice and audio), DESIGN-NOTES.md (a log record), and the planted fixture string in world_reach_ins_case.gd:73.

Guard: world_reach_ins_case.gd drops the prop_crew.gd key. Its final dict is dispatcher 2, flail 1, foreman 1, rivet_kit 1, roster_dig 1, bake_warm 1 (roster_dig and bake_warm go when C23 lands).

I chose this over emitting prop_crew's own hit_player signal: the roof falls after the crew may be freed, and the signal has other listeners.

**Left, with reasons.**
- _parts (roster_dig.gd:63 has_method, bake_warm.gd:329 call) is unit C23's. Do not touch roster_dig.gd or bake_warm.gd.
- _rest (dispatcher.gd 447/466, flail.gd 180, foreman.gd 346, which are 4 of the guard's counts and bmb_seams_case's allowed ._rest writers). Leave it for its own slice. The sites need two different owner operations (set to zero at spawn or prime, and raise to at least THROW_OPEN on a throw). A rename touches about 52 test files and must not hit the unrelated `_rest` members in mecha_motion, bay, storm_seek and hero_assets. A follow-up could add a `Chaser.prime_attack()` that sets `_rest = 0.0`, which makes foreman's `"_rest" in ally` line dead. But dispatcher's `add._rest = 0.0` equals `prime_attack()` for its hooker and plated_brute adds only if their stun_left and recover_left are 0 at spawn, which I did not prove.
- _on_slammed (rivet_kit.gd:1457 probe of the burrower and pit_jaw handlers). Not dead: rivet's breach calls it on burrowers and pit jaws. The fix is a rename, but it would ripple into checked citations:
- the burrower GAMEPLAY hash key in enemy_burrower_asset_test.gd;
- the citation text '(burrower.gd _on_slammed)' in src/world/park/park_pit.json (175, 179) and design-v3/park/stages/3-park_pit.md (161, 588), which code_citations_case checks;
- that case's planted fixture at line 69.
That is too much for one probe. Leave it, possibly to D12 or a later unit. A public wrapper would add a layer.
- The ratchet entry tarn_claw.gd ["_knock"] in warden_reach_ins_case is not in LEAD-307. Leave it.
- DESIGN-NOTES.md is a dated log record. Never edit it.

**Done looks like.** The finished unit, checkable at its head:
- consumable_runtime.gd has no `cancel_attack` text, and `git grep -w cancel_attack -- sketches/core-loop` prints nothing.
- flail.gd has no `_cancel_attack`, `_end_attack` or `_clear_telegraph`. EnemyBase, Counter and Chaser each define `drop_attack()`, and a new check pins the flail grab on a Counter in WARN, a Chaser in WINDUP, LUNGE or CALL, an idle one, and a bare node.
- `git grep -w _knocked_speed -- sketches/core-loop` prints nothing; `knocked_speed` is public on EnemyBase, and the swarm-remnant pin is 15f97acedacfe8993933040da1a1abc7db4d88bab20d8b7a5f4851c5737e8449.
- Combat's handler is `hurt_player`, and prop_crew binds it directly.
- The guards read:
  - world_reach_ins: dispatcher 2, flail 1, foreman 1, rivet_kit 1, roster_dig 1, bake_warm 1.
  - combat_helper_owners PRIVATE_PROBES_LEFT: rivet_kit.gd:_on_slammed and roster_dig.gd:_parts.
  - warden_reach_ins REACH_LEFT: tarn_claw.gd only.
- No test expectation changed except the documented re-pin and the calls to the new names.
- Checks: one plain `npm run sketch:fast -- --base origin/entropy/gate` is green, plus `npm run sketch:lint`, and `npm run check:docs` and `npm run check:project` for matchup_lab.md.

**Focused tests.**
- tests/consumables_test.gd
- tests/pole_flail_grip_test.gd
- tests/flail_swing_test.gd
- tests/unit_suite_test.gd (runs combat_helper_owners_case, warden_reach_ins_case, world_reach_ins_case, bmb_seams_case and any new case)
- tests/enemy_swarm_remnant_asset_test.gd
- tests/w45_perf_audit_unit4_test.gd
- tests/knockback_feel_test.gd
- tests/pack_stagger_test.gd
- tests/destructibles_combat_test.gd
- tests/weapon_cadence_test.gd
- tests/companion_ram_test.gd
- tests/crew_stride_test.gd
- tests/combat_knockback_test.gd
- tests/char_combat_test.gd
- tests/challenge_dials_stage_test.gd
- tests/challenge_dials_brindle_test.gd
- tests/escape_corridor_test.gd
- tests/ultimate_set_piece_test.gd
- tests/w47_h2_heroes_test.gd
- tests/warden_bodies_test.gd
- tests/warden_hook_test.gd
- tests/warden_reactor_test.gd
- tests/telegraph_timing_reactor_test.gd
- tests/enemy_prop_crew_test.gd
- tests/prop_crew_clearance_test.gd
- tests/enemy_drill_crew_asset_test.gd and tests/enemy_miniboss_asset_test.gd (hash pins that read counter.gd and enemy.gd; they should stay green)

**Risks.**
- The unit touches about 38 files, mostly mechanical renames. If one writer cannot finish, parts 1 and 2 form a whole first slice; parts 3 and 4 are independent and can follow.
- Changes to enemy.gd, combat.gd and counter.gd make sketch:fast pick a very wide test set, so expect a long run. Use the nohup and caffeinate wait from the writer rules.
- Part 2's pin test may need live enemies. Counter.stagger() runs `_end()`, and Chaser._end_attack touches AttackBudget and telegraph nodes, so a bare `.new()` instance may need to be in the tree or spawned through Game the way other enemy tests do.
- The swarm-remnant re-pin edits an expected value. It is allowed by precedent (C5, G23) only because the new pin is the old text with the rename. The PR text must say so, and the reviewer should reproduce it.
- Leave the per-tick `carrier is EnemyBase` short-circuit at combat.gd:3898 in place. It may be there for performance (a w45 perf test exercises _pin_step).
- Line-level conflicts with C23 in combat_helper_owners_case.gd and world_reach_ins_case.gd, a possible conflict with D12 on tools/attack_sheet_core.gd:502, and possibly with G46 on the tests/unit guards.
- The kite_dive_stack_test.gd:11 comment names `_on_player_hit`. Editing it shows up as an added comment line to added-comments.mjs; leaving it leaves a stale name.

**Not settled.**
- Whether hooker and plated_brute adds have stun_left == 0 and recover_left == 0 at spawn. This only matters if a later `_rest` slice replaces dispatcher's `add._rest = 0.0` with `prime_attack()`.
- Whether G46 or T27 touch tests/unit/world_reach_ins_case.gd, combat_helper_owners_case.gd or warden_reach_ins_case.gd. Their titles alone do not say.
- Whether park_pit.json's 'counter' text is shown to players or hashed into committed park graphs. That decides how much the `_on_slammed` rename would cost if a later unit takes it on.
- Whether `Counter.stagger()` and `Chaser._end_attack()` run on a bare `.new()` instance outside the tree, which decides how heavy part 2's pin test is. I did not run Godot.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- None that would break a test or change behaviour. I re-ran repo-wide `git grep -c -w` at 80ed26881 for _knocked_speed, _on_player_hit, cancel_attack and _cancel_attack, and searched *.tscn, *.tres, *.json, *.tsv, *.mjs, *.js, *.py, *.cfg, .agents, docs, adr and project-guide. The counts match the scope: _knocked_speed has 8 src files, power_read 3, 10 test files and 2 pool rows; _on_player_hit has the 11 test files with 19 lines plus the listed unrelated handlers. No knocked_speed, hurt_player or drop_attack exists anywhere, and no scene connection names any of these methods.
- Missing from the scope's leave list, harmless: project-guide/handoff/shared/world1/difficulty-plan.md:40 names `_on_player_hit`, but it points at tools/bot_driver.gd's own handler. Leave it.
- Hash pins the scope did not list: enemy_anchor_crew_asset_test, enemy_lamp_swarm_asset_test, enemy_line_cutter_asset_test and enemy_ramp_flipper_asset_test name counter.gd, but only in a line-2 comment. Each hashes only its own file (anchor_crew.gd, lamp_swarm.gd, line_cutter.gd, ramp_flipper.gd), so none breaks.
- Formal-model coverage. scripts/gate/model-receipts.test.mjs lists combat/consumable_runtime.gd (line 429) and combat/combat.gd (deferred-effects-safe row, line 556, and another row at 641) as covered files. After this unit, model receipts will report those two files as 'model not synced' until a sync note is written (LEAD-37). No coverage page under .agents cites any underscore name this unit removes (grep printed nothing), so citedNames does not break.

**Claims in the scope that are wrong.**
- Overlap with C23 is wider than the two tests/unit files. 86 files contain the word `_parts`. If C23 renames the static `_parts()` everywhere, it touches six of C22's src files: ballast_heavy.gd (78, 344), chaser.gd (97, 108), dispatcher.gd (84, 146, 196), foreman.gd (92, 147), prop_crew.gd (67, 104) and swarm_remnant.gd (186, 229). All six are line-disjoint from C22's edits. swarm_remnant's `_parts` sites come after `func _build_body()` (line 177), so C23 does not move BASE_LOGIC_SHA and C22's re-pin value stays 15f97ace... whichever lands first.
- The pin-test home is wrong. pole_flail_grip_test.gd builds FakeEnemy Node3D stand-ins with no Game, and unit_suite_test's header says its cases are pure unit cases. Neither can hold live Counter and Chaser enemies whose stagger() and _end_attack() touch AttackBudget and telegraph nodes. tests/flail_swing_test.gd already runs a real Game, spawns through `_combat.spawn_enemy`, and checks 'a held flail is not winding up or lunging'. That is the right file.
- The pin cases are incomplete. Today's code staggers a Counter in any phase other than ROAM, so LIVE must be pinned as well as WARN. A Chaser in RECOVER (state 3) only loses its telegraph, so it belongs in case (c). miniboss.gd and rogue.gd have `var phase := 1` and no stagger(), so they fall through to the plain telegraph clear; pin one of them too. Then the EnemyBase default drop_attack is checked on an enemy that has a phase.
- The D12 overlap is not tools/attack_sheet_core.gd. D12 is LEAD-350 (.md line pointers), and attack_sheet_core.gd:502 holds no .md pointer. The real file-level overlap is tests/pack_stagger_test.gd. Line 214 holds 'comps/roboquest/enemies-and-telegraphs.md:11' in a test message string, one of LEAD-350's 'three test-message strings', and C22 edits lines 142 and 167 of the same file.
- G46 overlap, which the scope left open, is likely: LEAD-347 lists the owner-guard misses in tests/unit/combat_helper_owners_case.gd, the same file whose PRIVATE_PROBES_LEFT C22 edits.

**Overlap with the unit in flight.**
- T25: none. tree_bot_test.gd, seed_replay_test.gd, scripts/sketch-fast.mjs and scripts/ci/selection-mutation.test.mjs are untouched.
- C23: file-level overlap in tests/unit/world_reach_ins_case.gd (dict lines 62-66), tests/unit/combat_helper_owners_case.gd (PRIVATE_PROBES_LEFT, lines 24-26), and probably the six src files above, all line-disjoint. Land C23 first (smaller); C22 then rebases two one-line list conflicts. The swarm-remnant hash is unaffected by C23.
- D12 (LEAD-350): tests/pack_stagger_test.gd. D12 would edit line 214 and C22 lines 142 and 167, so either order merges cleanly.
- G46: probably tests/unit/combat_helper_owners_case.gd (LEAD-347). Expect a list-line conflict; either order works.
- T27 (LEAD-260): no overlap seen. The touched tests print `[label] -> FAIL`, or `label -> FAIL` in enemy_swarm_remnant_asset_test, not a bare `FAIL label`.
- T28: none. No touched test starts with 'a'.
- G45 (LEAD-351, scripts/gate/model-receipts.mjs): none at the file level. C22 removes no name that a formal page cites.

**The plan the check recommends.** Keep the scope's four parts; two refinements leave less risk without adding code.

Part 2, flail call site:
- `if node is EnemyBase: node.drop_attack()` would replace a string probe with a type check. EnemyBase is a global class, combat.gd:3898 already uses `is EnemyBase`, and only EnemyBase and its subclasses will define drop_attack.
- This is optional. `has_method("drop_attack")` is not counted by any guard either.

Part 2, overrides:
- Counter `drop_attack()`: call stagger() when `phase != Phase.ROAM`, else super().
- Chaser `drop_attack()`: call `_end_attack(State.CHASE)` when `state in [State.WINDUP, State.LUNGE, State.CALL]`, else super().
- These match today's branches exactly: Phase.ROAM == 0, Chaser's enum is `{ CHASE, WINDUP, LUNGE, RECOVER, CALL }`, and state_name()[4] == "call". stagger is defined only at counter.gd:294, and _end_attack only at chaser.gd:454. No script extends chaser.gd, and no test stand-in defines stagger, _end_attack or _clear_telegraph.

Part 2, pin test:
- Put it in tests/flail_swing_test.gd. Spawn real enemies, set phase or state, then call `_combat.flail._take(enemy)`.
- `_take` survives the refactor, so the pin needs no edit afterwards and is not rewritten mid-unit. Release or clear the held body after each case.
- Cases:
  - Counter in WARN and in LIVE: staggers +1.
  - Counter in ROAM: no stagger, telegraph cleared.
  - Chaser in WINDUP, LUNGE and CALL: state CHASE, `_rest > 0`, out of AttackBudget.ATTACKING.
  - Chaser in CHASE and RECOVER: state unchanged.
  - A miniboss or rogue (phase 1, no stagger): only the telegraph cleared.
  - A bare Node3D: no error.
- If `_take` is too heavy to drive in isolation, the scope's fallback stands: call Flail._cancel_attack before the refactor and node.drop_attack() after. Rule 1 allows that as calling the new owner.

Part 4, kite_dive_stack_test.gd:11: leave the comment alone and list it for a later comment-strip slice. An edited comment line reads as an added comment.

Leave as the scope says: `_rest` (Counter already has a public prime_attack() at counter.gd:297, and foreman.gd:343 already prefers it), `_on_slammed` and `_parts`.

**What the brief must carry.**
- Deletion authority (rule 4): name the deletions explicitly as a delete item. The four `has_method("cancel_attack")` pairs at consumable_runtime.gd 247-248, 252-253 and 374-375, and the whole `elif kind == "netcaster":` branch at 264-267. They are not code the unit replaces, so without this the writer must only list them. Evidence: `git log -S 'func cancel_attack' 80ed26881` over the whole repository prints nothing.
- Re-pin authority (rule 1): authorize changing BASE_LOGIC_SHA in tests/enemy_swarm_remnant_asset_test.gd. Old b266145686845d5d9e2f2c7e0e5b99b3be24615371a6b48c6c6c5cfcc27ec3d9, new 15f97acedacfe8993933040da1a1abc7db4d88bab20d8b7a5f4851c5737e8449. I reproduced both with Node on a scratch copy: the slice before `func _build_body()`, minus the two static-var lines, contains exactly one `_knocked_speed` (line 146). The PR text must say so, and the reviewer should recompute it. No other hash pin covers a changed line: drill_crew pins Counter.take_damage (no _knocked_speed in it), miniboss pins Enemy._fill (no _knocked_speed in it), and the anchor_crew, lamp_swarm, line_cutter, ramp_flipper, catch_trap and burrower pins read their own files.
- Pin location and cases. Use tests/flail_swing_test.gd (real Game, spawn_enemy), not pole_flail_grip_test.gd or a tests/unit case. Pin Counter in WARN and LIVE (stagger), Counter in ROAM (telegraph only), Chaser in WINDUP, LUNGE and CALL (back to CHASE, rest set, budget released), Chaser in CHASE and RECOVER (state unchanged), a miniboss or rogue with phase 1 (telegraph only), and a bare Node3D (no-op). Prefer driving them through `_combat.flail._take(enemy)` so the pin stays unchanged across the refactor.
- Exact guard end states:
- world_reach_ins_case: combat.gd and prop_crew.gd keys removed, flail.gd 3 -> 1. flail's three are has_method("_end_attack") at 105, has_method("_clear_telegraph") at 108 and get("_rest") at 180.
- combat_helper_owners_case PRIVATE_PROBES_LEFT: ["rivet_kit.gd:_on_slammed", "roster_dig.gd:_parts"].
- warden_reach_ins_case REACH_LEFT: tarn_claw.gd ["_knock"] only.
- bmb_seams_case keeps flail.gd as an allowed ._rest writer (line 180 stays).
- Leave the world_reach_ins_case.gd:73 planted fixture string `Callable(fleet.combat, "_on_player_hit")` unchanged. It is a pattern control, not a caller.
- Leave unchanged: DESIGN-NOTES.md (a log record in scripts/ci/dated-records.json), project-guide/handoff/shared/world1/difficulty-plan.md:40 (bot_driver's handler), the comment at kite_dive_stack_test.gd:11, and the other _on_player_hit handlers. Those are in audio.gd, juice.gd, run_moments.gd, orbital_satellites.gd, tools/bot_driver.gd, tools/sysaudit/first_15_probe.gd and brindle_rim_throw_test.gd, plus sound_twins.gd's rows that name juice.gd and audio.gd.
- Formal coverage note: combat.gd and consumable_runtime.gd are covered files in the formal models (model-receipts.test.mjs 429, 556, 641). The writer must not edit coverage pages. The PR text says the change is a rename plus deletion of never-true probes, and the Gate adds the files to the LEAD-37 sync list.
- Tell the writer that prop_crew.gd:269 becomes `fleet.combat.hurt_player.bind(ROOF_BALL_DAMAGE, ROOF_SHOVE, kind)`. fleet.combat is untyped (`var combat` at fleet.gd:46), and no test assigns a stand-in fleet to a prop crew, so the bound-method access is safe.
- Overlaps and order: land C23 first, then rebase C22 over the two tests/unit list lines. C23's `_parts` sites in ballast_heavy, chaser, dispatcher, foreman, prop_crew and swarm_remnant are line-disjoint and do not move the swarm-remnant hash. D12 shares tests/pack_stagger_test.gd (its line 214 against C22's 142 and 167), and G46 probably shares combat_helper_owners_case.gd. All are line-disjoint or one-line list conflicts.
- Slice fallback: if one session cannot finish, parts 1 and 2 (with the flail pin) are the first whole slice, then parts 3 and 4.
