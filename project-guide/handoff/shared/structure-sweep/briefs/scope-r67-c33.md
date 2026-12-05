# Scope of unit C33, round 67

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C33: Enemy owns its kind lists and its knock call (LEAD-402, and the src part of LEAD-32)

**Why.** At tip aeb4f4105 both leads still hold, and the fix is small. (1) foreman.gd:442 `_crewable` repeats a literal list, ["foreman","warden","vault","miniboss","rogue_crane","rogue_skip","rogue_tender"]. That list is `_NON_ORDINARY` (enemy.gd:37) plus "foreman". The three rogue ids also appear in `RING_OUT_KEPT` (enemy.gd:34-35) and nothing checks them against `Rogue.ROWS`. (2) tarn_claw.gd reads and writes `enemy._knock` in 9 places (lines 136,137,139,141,265,266,443,457,549). That is the only entry left on `REACH_LEFT` in tests/unit/warden_reach_ins_case.gd:15-17. (3) rivet_kit.gd:1457-1458 does `if enemy.has_method("_on_slammed"): enemy._on_slammed(at, 1.0, 1.0)`. That is the only entry left on `PRIVATE_PROBES_LEFT` in tests/unit/combat_helper_owners_case.gd:27. After the change both guard lists are empty, one of the foreman list's two copies is gone, and a pin covers the rogue ids. The unit touches no formal-model file (`combat.gd` and `destructibles.gd` stay as they are) and no test's expected value changes.

**Files it would change.**
- sketches/core-loop/src/combat/enemy.gd
- sketches/core-loop/src/combat/foreman.gd
- sketches/core-loop/src/combat/tarn_claw.gd
- sketches/core-loop/src/combat/rivet_kit.gd
- sketches/core-loop/src/combat/burrower.gd
- sketches/core-loop/src/combat/pit_jaw.gd
- sketches/core-loop/tests/table_invariants_test.gd
- sketches/core-loop/tests/unit/warden_reach_ins_case.gd
- sketches/core-loop/tests/unit/combat_helper_owners_case.gd
- sketches/core-loop/tests/tarn_claw_drag_test.gd
- sketches/core-loop/tests/rivet_set_piece_test.gd

**Searches it ran.**
- git grep -n -P 'RING_OUT_KEPT|_NON_ORDINARY|is_ordinary_kind|_crewable|\b_knock\b|_on_slammed|REACH_LEFT|PRIVATE_PROBES_LEFT' TIP -- 'sketches/core-loop/*.gd': 9 `_knock` reach-ins in src outside Enemy and its subclasses, all in tarn_claw.gd (136,137,139,141,265,266,443,457,549). One private probe is in rivet_kit.gd:1457-1458. `_crewable` has 1 definition and 1 caller (foreman.gd:430/439). `is_ordinary_kind` has 6 callers in src (enemy.gd x3, ally_husk.gd:235, consumable_runtime.gd:351, netcaster.gd:300, enemy_motion.gd:150). Tools and many tests also touch `_knock` and `_on_slammed`; that is out of scope.
- git grep -n -P '"rogue_crane"' TIP -- src: found in 11 files. Only enemy.gd (2) and foreman.gd (1) are in this unit's scope.
- git grep -n -P 'is_boss_piece' TIP: roster.gd:262 holds it, and it is true for '<boss kind>_*' kinds not in Roster.ROWS. boss_target.gd:45 sets kind 'brindle_<role>' and joins Groups.ENEMY at :59, and it has is_dead() at :78, so a boss piece could reach `_crewable` today.
- git grep -n -P 'Target\.new\(\)' TIP -- src: only boss.gd:1322 and requisition.gd:88,116,133 create one, which is the Brindle fight only. The Brindle fight's only adds are lobbers (boss.gd:1015). flow.enter_boss emits stage_content_cleared('arena'), and combat frees every enemy on it (src/combat/README.md:38). world.gd:_physics_process returns unless flow.in_stage(), so the world director spawns nothing in the arena.
- git grep -n -P 'add_to_group\((Groups\.ENEMY|GROUP|"enemy"' TIP -- src: Groups.ENEMY holds enemy.gd bodies and boss_target.gd only. ally_husk, weak_part and the others use their own GROUP.
- git grep -n -P 'func knock\(' TIP -- src: 7 Enemy subclasses override knock(direction, force) (crew_fitter, dispatcher, miniboss, rogue, swarm_remnant, vault, warden) with 2 parameters. Adding a parameter to knock() is therefore ruled out.
- git grep -n -P 'func _on_slammed\(' TIP -- src: among Groups.ENEMY bodies only burrower.gd:250 and pit_jaw.gd:209 define it. cracked_cache.gd:198 extends device.gd (Node3D, not in Groups.ENEMY), so rivet's select() cannot reach it. tests/enemy_burrower_asset_test.gd:17 pins a SHA-256 of burrower `_on_slammed`'s text by name, so the handler must keep its name and text.
- git grep -n -w -P 'stop_knock|steer_knock|take_slam' TIP: 0 hits, so the new names are free.
- git grep -n -P 'REACH_LEFT|PRIVATE_PROBES_LEFT|_NON_ORDINARY|enemy\._knock|enemy\._on_slammed|is_ordinary_kind' TIP -- '*.md': 0 hits, so no doc edit is needed. The `RING_OUT_KEPT` mentions in WORLD-ROSTERS.md:76 still hold.

**Parts.**
- **1. Pin the rogue ids (LEAD-402), first commit.** In tests/table_invariants_test.gd `_rogues_are_bosses()`, which already loops `for id in Rogue.ROWS`, add `const Enemy := preload("res://src/combat/enemy.gd")` and two checks per id: `_t.check("rogue %s is always rescued from a ring-out" % id, id in Enemy.RING_OUT_KEPT)` and `_t.check("rogue %s is not an ordinary kind" % id, not Enemy.is_ordinary_kind(id))`. Both use public names only, so the test does not read `_NON_ORDINARY`. They pass on unchanged code. enemy.gd cannot preload rogue.gd because rogue.gd extends enemy.gd, so a test pin is the fix. A shared table would add a file for one list, so this plan does not make one.
- **2. foreman `_crewable` uses Enemy's kind test.** In src/combat/foreman.gd `_crewable`, replace the literal list line with `var other_kind := String(other.get("kind"))` and `return other_kind != "foreman" and is_ordinary_kind(other_kind)`. foreman extends enemy.gd, so the call needs no qualifier, the same way netcaster.gd:300 calls it. Keep the "foreman" exclusion: adding it to `_NON_ORDINARY` would change the 6 other is_ordinary_kind callers. Behaviour is the same for every kind except Brindle boss pieces ('brindle_*' boss_target bodies). Those are refused now and accepted before. The searches show no foreman can be live while a boss_target exists in normal play. The writer states that proof in the pull request.
- **3. One knock API on Enemy for tarn_claw (LEAD-32 src).** Add two public methods to src/combat/enemy.gd next to `knock()`. `func steer_knock(direction: Vector3, force: float) -> void` holds the current `_pull` body: `var lift := _knock.y; _knock = Vector3(0.0, lift, 0.0); knock(direction, force); _knock.y = lift`. The self call to knock() still dispatches to the subclass overrides, and the result matches the old 4 lines even when knock() returns early. `func stop_knock(keep_lift := false) -> void` sets `_knock = Vector3(0.0, _knock.y if keep_lift else 0.0, 0.0)`. In tarn_claw.gd, `_pull` (135-141) becomes one line, `enemy.steer_knock(toward - enemy.global_position, speed * float(enemy.weight))`, and its 4 callers (275, 309, 440, 464) are untouched. Lines 265-266 become `target.stop_knock(true)`, and the `var push` line goes. Lines 443, 457 and 549 become `enemy.stop_knock()`. Every target already passes `_movable`, `_seizable` or the drag filter, which require `weight` and exclude wardens and boss pieces, so all are enemy.gd bodies. Two methods are needed because `_pull` must read the lift back after knock(); one call with a mode flag would hide two meanings.
- **4. One public slam entry for rivet_kit.** Add a no-op `func take_slam(_at: Vector3) -> void: pass` to enemy.gd. Override it in burrower.gd and pit_jaw.gd with `func take_slam(at: Vector3) -> void: _on_slammed(at, 1.0, 1.0)`, and leave `_on_slammed`'s name and text alone, because the burrower asset test pins its SHA. In rivet_kit.gd `_breach`, replace lines 1457-1458 with `enemy.take_slam(at)`. That branch runs only for non-warden, non-boss-piece Groups.ENEMY members, which are enemy.gd bodies only, so every target has the method. Keeping a probe on a public name in burrower and pit_jaw, with no Enemy base method, was the other option. It is one function shorter, but it leaves duck-typing in rivet_kit and does not give Enemy the slam call, so the base no-op is preferred.
- **5. Empty both guard lists.** In tests/unit/warden_reach_ins_case.gd, change `REACH_LEFT` to `{}`. In tests/unit/combat_helper_owners_case.gd, change `PRIVATE_PROBES_LEFT` to `[]`. These are the guards, and no fixture or label changes. Both scans then require an empty result.
- **6. Pin before refactor (rule 3).** No existing test checks rivet's breach on a hidden burrower or pit_jaw, or that `_pull` keeps the vertical knock. Two pins go in first and must pass on unchanged code. (a) In tests/rivet_set_piece_test.gd: spawn a burrower (hidden after setup), run `_kit._breach(shape, at, ...)` with `at` inside MARKER_RADIUS, and check `slam_kills == 1` and that it is dead. The test already calls kit privates such as `_carve_late`. (b) In tests/tarn_claw_drag_test.gd: set an enemy's `_knock` to (3, 5, 0), call the claw's `_pull(enemy, toward, speed)`, and check that `_knock.y` is still 5 and the horizontal part points at `toward`. The tests already read `_knock`. If the writer finds an existing assertion that already covers either case, that pin is skipped and the report says so.

**Left, with reasons.**
- tools/power_read.gd:122 reads `target._knock`, and many tests read and write `_knock` or call `_on_slammed`. These are outside LEAD-32's src scope and rule 1 forbids weakening tests. Leave them.
- world_fx_word.gd `w._drift` is the file's own write. The LEAD-32 recheck drops it.
- The capture tool's reach is kept by LEAD-59. Leave it.
- The other `"rogue_crane"` copies in elements.gd, death_cause.gd, event_kinds.gd, pilot_story_rows.gd, work_orders.gd, tune_moments.gd, windup_rows.gd and rogue_director.gd are outside LEAD-402. table_invariants already pins Elements.BOSS_KINDS and DeathCause.ROGUES.
- Similar literal kind lists in linker.gd:206 and silt_boil.gd:237 are not in either lead. Leave them, or file a new lead.
- Do not add 'foreman' to `_NON_ORDINARY`, because that would change is_ordinary_kind for 6 other callers.
- Do not change knock()'s signature, because 7 subclasses override it with 2 parameters.
- Do not rename burrower `_on_slammed`, because enemy_burrower_asset_test pins its SHA by name.
- Do not edit combat.gd or destructibles.gd. Both are formal-model files, and this unit does not touch them.
- Do not edit pool.tsv. That is the Gate's record.

**Done looks like.** Ten conditions. (1) `git grep -n -P '\b_knock\b' HEAD -- sketches/core-loop/src/combat/tarn_claw.gd` prints nothing. (2) `git grep -n -P 'has_method\(\s*"_' HEAD -- sketches/core-loop/src/combat` prints nothing. (3) foreman.gd has no literal kind list. (4) `REACH_LEFT` is `{}` and `PRIVATE_PROBES_LEFT` is `[]`, and both cases pass. (5) table_invariants_test pins each Rogue.ROWS id against RING_OUT_KEPT and is_ordinary_kind. (6) The pins from part 6 pass before and after the refactor. (7) No expected value in any combat test changed. (8) enemy.gd gains exactly steer_knock, stop_knock and take_slam, and burrower.gd and pit_jaw.gd gain one take_slam override each. (9) combat.gd and destructibles.gd are untouched. (10) One plain `npm run sketch:fast -- --base origin/entropy/gate` and `npm run sketch:lint` are green.

**Focused tests.**
- tests/table_invariants_test.gd
- tests/unit/warden_reach_ins_case.gd (via its unit runner)
- tests/unit/combat_helper_owners_case.gd (via its unit runner)
- tests/enemy_foreman_test.gd
- tests/enemy_foreman_overtime_test.gd
- tests/foreman_sync_test.gd
- tests/tarn_claw_drag_test.gd
- tests/tarn_claw_freed_tow_test.gd
- tests/tarn_kit_test.gd
- tests/tarn_set_piece_test.gd
- tests/rivet_kit_test.gd
- tests/rivet_set_piece_test.gd
- tests/enemy_burrower_asset_test.gd
- tests/ring_out_test.gd
- tests/combat_rogue_test.gd
- tests/w45_neon_hardening_test.gd
- tests/w47_h2_heroes_test.gd

**Risks.**
- `_crewable` now also refuses Brindle boss pieces, which it accepted before. By reading, no foreman can be live alongside a boss_target in play: arena entry frees all enemies, Brindle adds are lobbers only, and the world director is gated on flow.in_stage(). The one exception is the dev console (src/dev/dev_fight.gd:88), which can spawn any kind in the arena. Even there a foreman would stop hiring the hull, caps and magnets, which was a bug, not a feature. The writer names this in the pull request and in the report.
- steer_knock must call knock() through self so the subclass overrides (dispatcher, crew_fitter, miniboss, rogue, swarm_remnant) still run. GDScript self calls are virtual. The tarn tests would catch a wrong push.
- take_slam overrides must match the base signature exactly, `(at: Vector3) -> void`, or Godot reports a signature mismatch on load.
- Possible file overlap with C32, which gives the special cues and the splitter break-cue rule one owner. combat_helper_owners_case.gd holds the special-tell emit guard (see LEAD-340 and LEAD-354), and foreman.gd calls SpecialCues.tell at :318 and :461. If C32's plan edits either file, land C33 first: its edits there are one line each (`PRIVATE_PROBES_LEFT`, `_crewable`), so C32 rebases trivially. No other round-67 candidate (G65, C34, G66, G67, T53, T54) needs these files on present evidence: none of our three test files has a bool-first `_check`, and our src files build no audio player. G65 could touch any .gd file with comments, and enemy.gd and rivet_kit.gd each have 2 comment lines. If G65 strips comments repo-wide, it conflicts at the file level and should land after C33.
- The rivet pin needs a live spawner and a kit in rivet_set_piece_test (1106 lines, game-heavy). If seating a burrower there is awkward, the writer may put the pin in rivet_kit_test.gd instead, and then names that file in place of rivet_set_piece_test.gd.

**Not settled.**
- I did not run Godot. The claim that boss pieces never meet a foreman rests on reading flow.enter_boss, combat's stage_content_cleared handler (described in its README, the handler body not read) and world._physics_process's in_stage() gate. I did not check whether `flow.in_stage()` is false in BOSS state; the writer confirms that with one read.
- Whether an existing tarn or rivet assertion already covers `_pull`'s kept lift or a breach on a hidden burrower. I found none by grep, but did not read every tarn and rivet test end to end.
- Whether C32's plan touches foreman.gd or combat_helper_owners_case.gd. Its scope is not in front of me, so the overlap is flagged as possible, not confirmed.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- No missed src caller breaks the plan. Re-run at aeb4f4105: `git grep -n -P '"_knock"|"_on_slammed"|"_crewable"|"_NON_ORDINARY"|"RING_OUT_KEPT"'` over sketches/core-loop finds only rivet_kit.gd:1457 in src. The other hits are reads in tests (shot_bits_live_test:414, tarn_kit_test:134/330/332, w45_combat_formal_fixes_test:579, w45_evolutions_test:121, all `get("_knock")`, out of scope) and the burrower SHA key. There are no .tscn group declarations of "enemy" (0 hits). No tool, scripts/*.mjs file, formal page or dated record names `_crewable`, `_NON_ORDINARY`, `REACH_LEFT`, `PRIVATE_PROBES_LEFT` or tarn's `_knock`.
- Missed pin, harmless if the writer respects it: tests/enemy_miniboss_asset_test.gd:130-135 reads enemy.gd's source and SHA-pins `_fill` by slicing from `func _fill(` to the next `\nfunc ` or `\n\n#`. The new enemy.gd methods must be separate functions and must not change any text inside `_fill`. Add this test to the focused list.
- Missed pin detail: enemy_burrower_asset_test slices `_on_slammed` from `\nfunc _on_slammed(` to the next `\nfunc ` and strips the edges. The `take_slam` override must be its own `func`, and the writer must not touch a byte of `_on_slammed`, including its blank lines. The scope covers the name but not the slicing.
- Focused-test gaps: tests/unit_suite_test.gd is the actual runner for both `tests/unit/*_case.gd` guards (name it). tests/enemy_burrower_test.gd, tests/enemy_pit_jaw_test.gd and tests/combat_codex_test.gd:316 drive `_on_slammed` through `events.slammed`. tests/tarn_set_piece_test.gd (extends tarn_claw_drag_test) is already listed.

**Claims in the scope that are wrong.**
- Part 3's claim that every tarn target passes `_movable`, `_seizable` or the drag filter (all requiring `weight`) is wrong for two `_pull` callers. Line 309 (rake_run) and line 464 (vice) loop `_enemies()` (tarn_claw.gd:126-127, any live Groups.ENEMY member), filtered only by `not combat.warden_or_boss_piece(enemy)`. The conclusion still holds: `_knock` is declared only in enemy.gd:100 (`git grep -n -P 'var _knock\b'` gives 1 hit), so every target that works today is already an enemy.gd body. In src, Groups.ENEMY holds only enemy.gd bodies and boss_target.gd, and boss_target.gd is excluded as a boss piece.
- The count 'is_ordinary_kind has 6 callers in src (enemy.gd x3, ...)' is off. enemy.gd has 1 definition (:170) and 2 calls (:177, :529). Together with ally_husk:235, consumable_runtime:351, netcaster:300 and enemy_motion:150 that makes 6 call sites, not 7.
- burrower.gd and pit_jaw.gd do not extend enemy.gd directly. Both extend counter.gd, which extends enemy.gd, and counter.gd declares its own `_pull(accel: Vector3) -> bool` (:342). The overrides still work, but the brief should say counter.gd sits between them and must not change. Two asset tests (catch_trap, drill_crew) read counter.gd's source.
- Part 2 says behaviour is unchanged except for Brindle boss pieces, and then relies on a proof that no foreman lives beside a boss_target. That is a gameplay change under Hard limit 1 ('No change to gameplay'), even if only the dev console can reach it. The scope flagged it as a risk, but a smaller plan avoids it entirely (see better_plan).

**Overlap with the unit in flight.**
- No round-66 unit is in flight. None of the other seven round-67 candidates needs this unit's files, on present evidence.
- C32 (LEAD-193) owns the Splitter break-cue copies in presentation/audio.gd, combat/special_cues.gd and scripts/audio-gate.mjs. It does not need foreman.gd or combat_helper_owners_case.gd. LEAD-340 is landed and LEAD-354 is not a C32 lead.
- C34: 0 AudioStreamPlayer/AudioStream hits in enemy.gd, foreman.gd, tarn_claw.gd, rivet_kit.gd, burrower.gd, pit_jaw.gd and counter.gd.
- T53: none of table_invariants_test, tarn_claw_drag_test, rivet_set_piece_test, rivet_kit_test or the two unit cases declares `func _check(` (0 hits). enemy_miniboss_asset_test has a bool-first `_check`, and this unit only runs it.
- G65 is the lint slice of LEAD-170. T51's record says the strip codemod finds no comment left to delete in any .gd file, so G65 edits scripts/sketch-lint*.mjs and its baseline, not these .gd files. The four comments left in enemy.gd and rivet_kit.gd are `# quirk:` lines that the rule keeps. This unit adds no comment, so no landing order is needed.
- G66, G67 and T54 touch scripts/gate/model-receipts.mjs, ffmpeg/ssh tools and platform-pin tests. None of them is in this unit's file set.

**The plan the check recommends.** Keep parts 1, 3, 4, 5 and 6 with three changes.

(a) Part 2, the behaviour-exact form: in foreman.gd `_crewable`, replace the literal list with `var other_kind := String(other.get("kind"))` and `return other_kind != "foreman" and not _NON_ORDINARY.has(other_kind)`. foreman extends enemy.gd, so the bare inherited constant is its own member. The warden reach-in regex needs a `x.` prefix and does not flag it, and bmb_seams only checks `._rest`. This removes the rogue ids from foreman (LEAD-402) and keeps Enemy as the single owner. It drops the Brindle boss-piece change and the in_stage()/dev-console proof, which removes the scope's first open question. Use `is_ordinary_kind` only if the Gate rules the dev-console change acceptable under Hard limit 1, and say so in the brief.

(b) Part 1: `const Rogue` in table_invariants_test.gd already preloads rogue.gd, which extends enemy.gd. The pin can read `Rogue.RING_OUT_KEPT` and `Rogue.is_ordinary_kind(id)` with no new preload line. If the writer finds that inherited-constant access through the subclass does not resolve, they fall back to the scope's `const Enemy` preload.

(c) Part 6: the rivet pin should drive `_kit._breach(...)` directly, not a full landing, so that no `events.slammed` emit can reach burrower/pit_jaw through `_reaction_bus.slammed.connect(_on_slammed)` (burrower.gd:52, pit_jaw.gd:47) and pass without the direct call. It should cover a hidden burrower inside MARKER_RADIUS (slam_kills 1, dead), and ideally a pit_jaw in WARN/LIVE at its telegraph centre too, because otherwise the pit_jaw `take_slam` override has no test at all. The tarn pin should cover both lift-keeping sites: `_pull` (lines 135-141) and the drag arrival (lines 265-266, `stop_knock(true)`).

Optional, about the same amount of code: give `steer_knock` the signature `(toward: Vector3, speed: float)`, compute direction and `speed * weight` inside Enemy, and delete tarn_claw `_pull`. Its 4 callers (275, 309, 440, 464) then call `enemy.steer_knock(point, speed)`. No test calls `_claw._pull` (`git grep -n -P '\._pull\('` gives 0 hits). Do not name any new Enemy method `_pull`, because counter.gd already declares `_pull(accel)`.

**What the brief must carry.**
- Hard limit 1: `_crewable` must keep exact behaviour. Use `not _NON_ORDINARY.has(other_kind)` plus the "foreman" exclusion, not `is_ordinary_kind`, unless the Gate explicitly accepts that Brindle boss pieces (boss_target.gd kind 'brindle_<role>', in Groups.ENEMY) become uncrewable. Today only the dev console (src/dev/dev_fight.gd) can bring a foreman into the arena.
- The new enemy.gd methods (`steer_knock`, `stop_knock`, `take_slam`) go in as separate functions placed away from `_fill`. tests/enemy_miniboss_asset_test.gd SHA-pins enemy.gd `_fill` by slicing from `func _fill(` to the next `\nfunc ` or `\n\n#`. In burrower.gd, place `take_slam` as its own `func` and do not edit `_on_slammed`: enemy_burrower_asset_test SHA-pins its text by slicing to the next `\nfunc `.
- burrower.gd and pit_jaw.gd extend counter.gd, which extends enemy.gd. Do not change counter.gd: catch_trap and drill_crew asset tests read its source. counter.gd already has `_pull(accel)`.
- In `steer_knock`, call `knock()` on self, not super, so that the overrides in crew_fitter, dispatcher, miniboss, rogue and swarm_remnant (and the no-ops in vault and warden) still run. The 547-549 site in `_launch_seized` is zero-then-knock: it becomes `enemy.stop_knock()` followed by the existing `enemy.knock(...)` line, inside the same `has_method("knock")` guard.
- Lines 309 (rake_run) and 464 (vice) pull every live non-Warden, non-boss-piece Groups.ENEMY member, not only `_movable` ones. They are still enemy.gd bodies, because `_knock` exists only there. State this in the PR rather than the `_movable` claim.
- Rivet pin: call `_kit._breach(shape, at, heading, reach, pins, damage)` directly, never a full landing, so `events.slammed` cannot reach the handlers through `_reaction_bus.slammed` and mask the direct call. Pin a hidden burrower (and a WARN/LIVE pit_jaw if it is practical). Each pin must pass on the unchanged code first. No existing test covers rivet->burrower/pit_jaw: enemy_burrower_test, enemy_pit_jaw_test and combat_codex_test all use `events.slammed.emit`.
- Tarn pin: cover the kept lift in `_pull` and at the drag arrival (265-266), and the zeroed knock at a tow or hurl site. The tests may read `_knock` as they already do (tarn_claw_drag_test:196, tarn_kit_test:134).
- Focused tests: add tests/unit_suite_test.gd (it runs both guard cases), tests/enemy_miniboss_asset_test.gd, tests/enemy_burrower_test.gd, tests/enemy_pit_jaw_test.gd, tests/combat_codex_test.gd and tests/tarn_set_piece_test.gd to the scope's list.
- Expect sketch:fast's tier-2 stand-in pick (unit G30) to add tests that load tests/doubles/boss_spawner_double.gd and spine_spawner_double.gd, because they define `knock` but not `steer_knock`, `stop_knock` or `take_slam`. That is extra runtime, not a failure: no such double can reach tarn or rivet today without crashing on the missing `_knock`.
- No doc, formal page, pool.tsv, sketch-lint baseline or package.json edit. The L11 baseline counts for rivet_kit.gd and tarn_claw.gd are raw pilot-ID comparisons, which this unit does not change. Neither combat.gd nor destructibles.gd is touched.
