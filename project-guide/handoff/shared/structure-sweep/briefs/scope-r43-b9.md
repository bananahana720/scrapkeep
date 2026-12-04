# Scope of unit B9, round 43

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** B9 (TT-14): the cadence fire hand leaves tools/bot_driver.gd and goes into a new file, tools/bot_cadence.gd. The driver keeps a five-line guard and one call.

**Why.** At 42582d118 the driver has 4,380 lines (the pool row still says 4,710). Of the five pieces left in TT-14, the cadence fire hand is the largest one that is self-contained, and it has the smallest call surface. It is `_cadence_fire_hand` (lines 3938-4139, 202 lines) plus `_roll_cadence_window` (3930-3935). It owns 10 fields (392-401) and only 3 places outside it write them. Two driver sites call it: `_drive` at 3925 and `_turret` at 3559. Every test reaches it through `_cadence_fire_hand()`, which stays as the driver's guard, so 9 of the 10 test call sites do not change. The other candidates are worse value or more coupled:
- `_graph_path` is 27 lines with 4 driver lines and 2 outside files.
- The tree picks have 25 driver lines and 12 outside files that reach `tree_picks`, `tree_policy` and `_answer_pending_tree`.
- The gate group pattern matches 95 driver lines and 96 other files.
- The notes already got public calls in B6.
The cut removes about 225 lines from the driver (to about 4,155) and adds about 230 lines in one new file. It adds no new layer: the precedent is B8's `tools/bot_climb.gd`, which takes `game` plus what it needs at `_init`, and which the driver holds in a typed field.

**Files it would change.**
- sketches/core-loop/tools/bot_cadence.gd (new)
- sketches/core-loop/tools/bot_cadence.gd.uid (new, made by the Godot import; B8 committed bot_climb.gd.uid)
- sketches/core-loop/tools/bot_driver.gd
- sketches/core-loop/tests/bot_cadence_band_test.gd
- sketches/core-loop/tests/bot_skill_bar_test.gd
- sketches/core-loop/tests/weapon_driver_test.gd
- scripts/challenge/gates.mjs
- scripts/challenge/gates-lib.test.mjs
- scripts/challenge/README.md (one phrase at line 128)

**Searches it ran.**
- T=42582d118bbdd44e1fa03c2fb8471c14ac11633d. `git show ${T}:sketches/core-loop/tools/bot_driver.gd | wc -l` printed 4380. bot_climb.gd has 182 lines.
- `git show ...bot_driver.gd | grep -n -P '^(class |func |static func )'` found no inner classes left (B6 moved the rings out) and about 200 funcs. The cadence hand is at 3930-3935 and 3938-4139.
- `git grep -n -P '_cadence_|_roll_cadence_window|cadence_fire_hand|_sheet_hold_fire|_set_piece_up\(|_chain_driving' ${T} -- sketches/core-loop scripts`. The driver's cadence fields are read and written only inside the hand, plus `_throw_hold` at 612-613 and 617-618 (lob reach and flight) and `_on_stage_entered` at 803-811 (9 resets; `_cadence_index` is never reset). Outside callers: bot_cadence_band_test.gd has 8 `drv._cadence_fire_hand()` calls and one pair of `_roll_cadence_window()` calls at line 135; bot_skill_bar_test.gd:277 has 1 `_cadence_fire_hand()` call. No test reads any `_cadence_*` field. Hits in micro_mutations, audio.gd, music_engine, sfx_bank and aim_reticle are unrelated names.
- `git grep -n -P '_totals' ${T} -- .../bot_driver.gd`: `_totals` is declared once at line 414 and never reassigned. The hand does 15 cadence_windows/cadence_hits bumps, and `record()` reads them at 4363. `git grep -c -P 'cadence_windows|cadence_hits'`: bot_cadence_band_test 16 hits, matchup_lab_driver_test 4 (`driver._totals.get`), bot_driver 15.
- `git grep -n -P '\.band\s*=[^=]|^\s*band\s*='`: 10 GDScript sites set `band` after construction (bot_run.gd:223, boss_weak_crew_test x3, bot_cadence_band_test:126, bot_charge_read_test, park_reactor_prelaunch_test x2 including `= null`, w1_stall_replay_test x2). So `band` must be passed per call. `seed_value` is set only in `_init` (436). The driver's `source` is never reassigned (0 hits).
- Preload uses outside 3930-4139 (each count includes the preload line itself): WeaponDriver 1, SkillBand 1, Pattern 3, AbilityState 16, Weapons 4. So the WeaponDriver preload (line 11) and the SkillBand preload (line 15) leave the driver. `git grep -P 'BotDriver\.(SkillBand|WeaponDriver|Pattern)'` found 0 hits.
- `git grep -n -l 'bot_driver' ${T} -- sketches/core-loop scripts` found 114 files. In scripts/: challenge/README.md, challenge/gates-lib.test.mjs, challenge/gates.mjs, challenge/lib.test.mjs, ci/affected.mjs, redteam/README.md, redteam/lib.mjs, redteam/lib.test.mjs, sketch-lint.test.mjs. 71 tests/*.gd files name bot_driver.
- Source scans of the driver, found with `git grep -n -P '(get_file_as_string|FileAccess\.open|readFileSync)[^\n]*bot_driver'` plus a SourceScan search:
- bot_cadence_band_test.gd:571 is the deaf-bot `\bbeat\b` scan.
- bot_skill_bar_test.gd:140 checks for no special_*/line_*/bay_pick key writes.
- weapon_driver_test.gd:275 checks for no `weapon_driver._` reach.
- gates-lib.test.mjs:467-478 runs driverAudioReads on bot_driver.gd and bot_kite.gd.
- gates.mjs:36 and 242 (`DRIVER`) set gate 4's auditFree from bot_driver.gd only.
- lib.test.mjs:1132 is the fairness-copy scan; the hand holds no fairness line, so it needs no change.
- Line citations, from `git grep -n -P 'bot_driver\.gd[:#L ]+\d{2,}' ${T}`: 7 hits. Only three cite current driver lines: DESIGN-NOTES.md:2719 (`:257`, a log in dated-records.json), design-v3/SKILL-BAR.md:500 (`:32-35`) and park/stages/4-park_sinkhole.md:487 (`:178`). All three are already wrong at this tip. tools-tests.md:265 is frozen. No hash or SHA of bot_driver.gd exists anywhere, and no doc cites `_cadence_fire_hand` (`git grep` outside the driver and tests found only pool.tsv:179).
- Lint: sketch-lint.baseline.json L19 (a 'keys' shape, file-level; stale keys fail with 'no longer offends') lists bot_cadence_band_test.gd and bot_skill_bar_test.gd as hand source-readers. No baseline entry names bot_driver, bot_climb or bot_cadence.
- sketch-fast.mjs stemTests (396-400): a changed `tools/bot_cadence.gd` picks every test whose basename starts with `bot_cadence_`, which includes bot_cadence_band_test.gd. defaultWidth is min(16, cpus - load), and this Mac reports 18 cpus. The summed timings of the 71 tests that name bot_driver come to about 5,909 s, with the longest at posture_bands_swarm 718 s and posture_bands 706 s.
- Overlap: `git grep -c audio` on the B9 files finds 1 hit, a comment in bot_cadence_band_test:16. `git grep beacon|drain_dig` on the driver finds 12 reads of `game.flow.beacon.global_position`, `terrain.beacon_point` and the `beacon_unsealed` signal, none inside the cadence code. G31's files (selection-mutation.test.mjs, sketch-fast.mjs, known-failing.test.mjs, lib/git.mjs, dated-records.mjs, hooks/pre-push) are disjoint from scripts/challenge/.

**Parts.**
- **1. Pin before any change (evidence, not committed).** In the writer's checkout at the base, before the first commit, run tools/bot_run.gd headless 12 times. HOME is the scratch mac-home and the flags are `--headless --fixed-fps 90 --path . --script res://tools/bot_run.gd --`. Each run uses `--policy=skipper --seeds=1 --table=park --gate=1 --ticks=9000`, once for each of `--pilot=pylon_engineer|runner_gunner|demolitions_caster|tarn|tally|remembered_cannon` and each of `--band=expert|novice`, with `--out=<abs>/artifacts/local/b9-before/<pilot>-<band>`. Repeat with b9-after on the head. Compare the rows with a small node one-liner that ignores wall_seconds, run_id and comic_page (skill_band_test's IGNORED list minus `band`). The rows carry cadence_windows, cadence_hits, shots and kills, so equal rows mean the bot fires the same. This proof is needed because no existing test pins absolute cadence counts: bot_cadence_band_test checks orderings and unbanded==expert only.
- **2. New owner tools/bot_cadence.gd.** `extends RefCounted`, with preloads of AbilityState, Pattern, SkillBand and WeaponDriver. `_init(game_ref, source_ref, seed_value: int, totals: Dictionary)` stores the game, the driver's Intent.Scripted source, the seed and the driver's `_totals` dictionary. Dictionaries are shared by reference, so `record()`, matchup_lab_driver_test and the 16 test reads of `drv._totals[...]` stay as they are. Private fields: `_index` plus the 9 reload/window/lock/lob fields, moved word for word.

Public calls:
- `fire(band) -> void`: the body of `_cadence_fire_hand` from line 3941 on (the abilities and weapon-slot check, the combat lookup and the six trigger branches), moved word for word, with `_totals` meaning the stored dictionary.
- `roll_window(band) -> bool`: was `_roll_cadence_window`. It uses `band.hits_window(idx)`, or `SkillBand.roll_window(seed, idx, expert window_last)` when there is no band. The `_index` increment and the `lock_late = (_index % 2) == 0` read stay in the same order.
- `aim_lob(reach_m: float) -> void`: sets reach and flight. Flight is 0.0 when `reach_m == 0.0`, otherwise `clampf(reach_m / 22.0, 0.35, 1.1)`. This is exact for both `_throw_hold` branches, and NaN behaves as before.
- `reset() -> void`: the 9 stage-entry resets, not `_index`.
- **3. Driver keeps one small call.** In bot_driver.gd:
- Add `const BotCadence := preload("res://tools/bot_cadence.gd")` and `var _cadence: BotCadence` (typed, as the Gate did for `_climber`).
- In `_init`, after `seed_value = seed_number`: `_cadence = BotCadence.new(game, source, seed_value, _totals)`.
- `_cadence_fire_hand()` keeps only its driver-owned guard (`_cast_phase`, policy traversal, `_chain_driving`, `_set_piece_up()`, `_sheet_hold_fire`) and then calls `_cadence.fire(band)`. This keeps `_drive`:3925, `_turret`:3559, the 8 calls in bot_cadence_band_test and the one in bot_skill_bar_test:277 unchanged.
- `_throw_hold` 612-613 becomes `_cadence.aim_lob(0.0)`, and 617-618 becomes `_cadence.aim_lob(reach)`.
- `_on_stage_entered` 803-811 becomes `_cadence.reset()`, keeping `_sheet_hold_fire = false` in the driver.
- Delete `_roll_cadence_window`, the 10 fields at 392-401, and the WeaponDriver and SkillBand preloads, which have no other use.
- **4. Tests call the new owner.** bot_cadence_band_test.gd:135 becomes `plain._cadence.roll_window(plain.band) != expert._cadence.roll_window(expert.band)`, following B8's `_driver._climber.route(...)`. No expected value changes.
- **5. Keep the source guards whole (no test weakened).** The moved code is exactly what the deaf-bot and reach-in scans exist to cover, so each scan must also read the new file. Add checks; do not rename any:
- bot_cadence_band_test `_check_tarn_deaf_bot_source`: also scan res://tools/bot_cadence.gd.
- bot_skill_bar_test `_scan_source`: also scan the new file.
- weapon_driver_test `_check_structural_boundaries`: add a `SourceScan.text(_t, "res://tools/bot_cadence.gd")` check for `weapon_driver._`.
- gates-lib.test.mjs:467: read bot_cadence.gd beside bot_kite.gd.
- gates.mjs: `DRIVER` becomes a list, with `audio = DRIVERS.flatMap((f) => driverAudioReads(readFileSync(f, "utf8")))`.
- scripts/challenge/README.md:128: name both files.
Read the new file through SourceScan.text, never with a second FileAccess hand read, so the L19 baseline stays as it is.
- **6. Checks.** - One plain `npm run sketch:fast -- --base origin/entropy/gate`. It picks about 71 tests that name bot_driver (about 5,900 s summed, about 16 wide here, with 718 s posture_bands_swarm as the longest), plus bot_cadence_band_test by stem, plus folder scans. Expect about 15-25 min with the slot wait and import; run it under nohup with `caffeinate -w`.
- `npm run sketch:lint`, `npm test` (covers gates-lib.test.mjs), `node scripts/ci/format-changed.mjs --base origin/entropy/gate`, `npm run lint:js`, `npm run check:docs` and `npm run check:project` (for the README).
- The before/after bot_run comparison from part 1: 12 runs per side, launched in parallel, about 3-5 min per side by skill_band_test's 17 runs in 226 s.
- Focused tests the plain call should already include: bot_cadence_band_test (11 s), bot_skill_bar_test (208 s), matchup_lab_driver_test (21 s), weapon_driver_test (9 s), skill_band_test (226 s, plain==expert whole runs).

**Left, with reasons.**
- `_graph_path` (27 lines): too little value for a unit; a later unit could fold it into tools/bot_climb.gd.
- Tree picks, notes and the gate group: each touches 12 to 96 outside files, which is too much for this slice. The gate group's `_gate_*` state is shared with `_to_gate` and `_act`.
- scripts/ci/affected.mjs GODOT_HUB_PATTERN lists bot_driver.gd but not bot_climb.gd or the new file. That is CI sharding width, not correctness; B8 left it too. Note it as a lead.
- The stale line citations in design-v3/SKILL-BAR.md:500 (`bot_driver.gd:32-35`) and park/stages/4-park_sinkhole.md:487 (`:178`) are already wrong at this tip. Removing two preloads moves them by another 2 lines. Record them as a lead, not part of this unit. DESIGN-NOTES.md is a log in dated-records.json and tools-tests.md is frozen: never edit either.
- gates.mjs scans only the driver while gates-lib.test.mjs also scans bot_kite.gd. That mismatch predates this unit; adding kite to the gate is a lead, not this unit.
- Moving cadence_windows/cadence_hits onto the hand: this alternative needs about 20 test reads rewritten to `drv._cadence.*`. The shared `_totals` dictionary leaves less code.

**Done looks like.** The cadence fire hand works the same from its new file:
- tools/bot_cadence.gd (with its .uid) owns the cadence state and the calls `fire(band)`, `roll_window(band)`, `aim_lob(reach_m)` and `reset()`.
- tools/bot_driver.gd has no `_cadence_*` field, no `_roll_cadence_window` and no WeaponDriver or SkillBand preload. Its `_cadence_fire_hand()` is the guard plus one call, and its line count falls from 4,380 to about 4,155.
- Every test expectation is unchanged. The only test edit outside the guards is line 135's call to the new owner.
- The deaf-bot, key-write and weapon_driver reach-in scans, and gate 4's auditFree, now cover both files.
- The 12 bot_run rows are equal before and after, apart from wall_seconds, run_id and comic_page.
- The plain sketch:fast, sketch:lint, npm test, format-changed, lint:js, check:docs and check:project all pass.
- There is no file-level overlap with S9, C14 or G31, so B9 can land in any order relative to them.

**Focused tests.**
- tests/bot_cadence_band_test.gd
- tests/bot_skill_bar_test.gd
- tests/matchup_lab_driver_test.gd
- tests/weapon_driver_test.gd
- tests/skill_band_test.gd
- scripts/challenge/gates-lib.test.mjs (npm test)
- before/after tools/bot_run.gd rows: 6 pilots x {expert, novice}, skipper, seed 1, park table, gate 1, 9000 ticks

**Risks.**
- The hand keeps references to the driver's `source` object and `_totals` dictionary. Both are safe today because neither is ever reassigned (0 grep hits), but a future reassignment would silently split them. A test in bot_cadence_band_test already compares drv._totals counts, so a split would show there.
- If the scans in part 5 do not cover the new file, the deaf-bot guard (gate 4 auditFree) quietly stops covering Tarn's beats-trigger hand. The review must check part 5.
- Field initializer order in `_init`: `_cadence` must be built after `seed_value = seed_number`. `_totals` and `source` are member initializers, so they already exist at `_init`.
- `aim_lob(0.0)` uses a sentinel. A two-call form (`aim_lob`/`clear_lob`) is the alternative if the reviewer objects; both are exact.
- A second FileAccess hand read of a script path, instead of SourceScan.text, still passes L19 because both files are on the file-level baseline. If the writer instead rewrites the existing read to take a variable path, L19 may stop flagging the file and the baseline would then fail with 'no longer offends'.
- The sketch:fast call is long (about 71 tests) because any bot_driver.gd change selects every test that names it. B6 and B8 paid the same cost.

**Not settled.**
- I could not confirm the file name and row shape that tools/bot_run.gd writes under --out. The writer should read bot_run.gd's writer, or skill_band_test's `_row` reader at about line 70, before writing the comparison one-liner.
- I did not check by reading the moved code whether Sable's `_turret` path is reached in a 9000-tick skipper park run. If it is not, add one `--policy=completionist --pilot=pylon_engineer` pair to the comparison.
- I did not run Godot or node. Everything here comes from reading at 42582d118.
- Whether the review panel accepts the shared `_totals` dictionary or wants the counters on the hand. I recommend the dictionary because it leaves less code; the PR text should name the alternative.
- S9's exact file list is not in front of me. My overlap check rests on the B9 files having no audio lookups (1 hit, a comment).

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- No code caller is missing. I re-ran the search as `git grep -n -P '_cadence_|_roll_cadence_window|cadence_fire_hand' ${T} -- sketches/core-loop scripts project-guide`. Outside the driver, the only hits are the test calls the scout found and names in micro_mutations, audio, music_engine, sfx_bank and aim_reticle that are not related. One count is off: bot_cadence_band_test.gd calls `drv._cadence_fire_hand()` 9 times (lines 155, 218, 269, 319, 372, 422, 472, 480 and 631), not 8. With bot_skill_bar_test.gd:277 that makes 10 hand calls, and none of them changes.
- 14 subclasses extend BotDriver: Probe and DriveProbe in bot_brindle_rings_test, and the subclasses in bot_charge_read, bot_charge_recover, bot_plant_climb, bot_rogue_rib, bot_sling_drop, park_reactor_bot_hand, park_reactor_boundary, park_reactor_prelaunch, park_reactor_repeat, park_reactor_sheet_bot, plus tools/matchup_lab.gd DuelDriver and tools/priority_proof.gd PriorityDriver. I read every `_init` they declare, and each calls `super(game_ref, policy, seed)`, so `_cadence` gets built. None overrides `_cadence_fire_hand`, `_roll_cadence_window` or `_throw_hold`. DriveProbe overrides `_drive` and so never reaches the hand. The scout did not check any of this.
- Missed pin, GATE.md:84: "A `bot_driver` change moves every bot stream: rerun all bot shards and bands, and put `posture_bands_test` and `posture_bands_reactor_test` in that pull request's focused set." Neither test is in the scout's focused set.
- Dynamic and reflective lookups: `git grep` for call/has_method/get/set with a `_cadence`, `_throw_hold` or `_on_stage_entered` string found 0 hits. `get_script_constant_map` is read on the driver only for CAST_GAP, ULT_CROWD, ULT_CORE_REACH and ULT_CROWD_RADIUS (bot_skill_bar_test) and SHEET_HAND_REACH (park_reactor_bot_hand_test), and none of them moves. No .tscn, .tres, .tla, .cfg or .json file names bot_driver, and its uid (uid://bwav78gpw2ewg) appears only in its own .uid file.

**Claims in the scope that are wrong.**
- The checks part says the plain `npm run sketch:fast -- --base origin/entropy/gate` will already run bot_skill_bar_test (208 s) and skill_band_test (226 s), and its time estimate counts posture_bands_test (706 s). It will not run them. sketch-fast's `plan()` moves every test whose first five lines carry `# smoke: bots` into `bot_shards` and does not run it unless the run is named (`--test` sets allowBots: true). Those three tests carry that marker. Of the 66 tests/*.gd files that contain `res://tools/bot_driver.gd`, 9 are bot-marked: alpha_posture_bands_w23, arrival_census, bot_chain_hand, bot_park_stage3_break, bot_run_end, bot_skill_bar, bot_world_arrivals, pocket_entry and posture_bands. The plain call lists those 9 and does not run them.
- skill_band_test does not name bot_driver.gd (0 hits). It names bot_run.gd, skill_band.gd, posture_sweep.gd, child_runs.gd and t.gd. It is reached only at tier 2 through bot_run.gd, which exactly 25 tests name; HUB_TESTS is 25 and the skip test is `>`, so it is just barely picked. Even then it goes to bot_shards and does not run.
- The 'about 71 tests' count is loose. 66 test files contain the `res://tools/bot_driver.gd` path (bot_driver.gd is a hub: 66 is more than 25). The scout's 71 includes files that mention the driver only in prose comments.
- Part 5 says to read the new file "through SourceScan.text" in bot_cadence_band_test. That test does not preload SourceScan today: its line 571 is a hand `FileAccess.get_file_as_string`. The writer has to add the preload or keep FileAccess. Both pass L19, because L19 has a file-level 'keys' baseline that lists bot_cadence_band_test.gd and bot_skill_bar_test.gd.
- The rest checks out at 42582d118. The driver is 4,380 lines. The hand is at 3938-4139 and `_roll_cadence_window` at 3930-3935. The fields are at 392-401. `_throw_hold` writes at 612-613 and 617-618. `_on_stage_entered` resets at 803-811 and never resets `_cadence_index`. The call sites are `_turret`:3559 and `_drive`:3925. Outside the hand, WeaponDriver and SkillBand are used only by their preload lines (counts 1 and 1). `source`, `game`, `seed_value` and `_totals` are never reassigned after `_init` (0 hits for `.source=`, `.game=`, `.seed_value=` and `_totals=` on any driver variable). No doc outside pool.tsv names `_cadence_fire_hand`, and the only cadence_windows/cadence_hits readers outside the driver are bot_cadence_band_test (16) and matchup_lab_driver_test (4). I also confirmed `aim_lob(0.0)` against both `_throw_hold` branches: it is exact.

**Overlap with the unit in flight.**
- S9 (SOUND-06, audio lookups) does not overlap. bot_driver.gd has 0 `\baudio\b` hits. Among the B9 test files, the only audio hit is a comment at bot_cadence_band_test.gd:16. The audio words in gates.mjs (4) and gates-lib.test.mjs (6) are the deaf-bot audit's own `audio` variable and test strings, not audio-node lookups.
- C14 (CORE-05, beacon.gd) does not overlap. The three B9 test files have 0 `beacon` hits, and the driver's beacon reads are not inside the cadence code.
- G31 (LEAD-235, 236, 240 and 246) does not overlap at the file level: its files are selection-mutation.test.mjs, sketch-fast.mjs, known-failing.test.mjs, lib/git.mjs, dated-records.mjs and hooks/pre-push, and B9 edits none of them. B9 only runs sketch-fast.mjs.
- B9 can land in any order. If B9 also takes in LEAD-208 and LEAD-226 (see better_plan), those two leads belong to no other candidate this round.

**The plan the check recommends.** Keep the scout's code design: a new tools/bot_cadence.gd (RefCounted) built in `_init` after `seed_value`, holding game, source, seed and the shared `_totals`, with `fire(band)`, `roll_window(band)`, `aim_lob(reach_m)` and `reset()`. The driver keeps `_cadence_fire_hand()` as its guard plus `_cadence.fire(band)`, and the WeaponDriver and SkillBand preloads go. For these files it leaves the least code.

Two changes to the guard part leave less duplication and close two open leads in the same lines:

(a) LEAD-208 (from B6) and LEAD-226 (from B8) both ask for the deaf-bot and audio guards to cover the files split out of the driver. B9 edits exactly those guards, so it should widen them once instead of adding only bot_cadence.gd:
- gates.mjs `DRIVER`
- gates-lib.test.mjs:467-478
- bot_cadence_band_test `_check_tarn_deaf_bot_source`
Widen them to bot_driver.gd plus every `res://tools/*.gd` the driver preloads. After the cut that is bot_cadence, bot_kite, bot_fairness, bot_loops, bot_brindle_rings and bot_climb; skill_band.gd moves under bot_cadence. Use either an explicit list or a regex over the driver's `preload(\"res://tools/...\")` lines.

Do not use every tools/bot_*.gd, which is what LEAD-226 literally says. I ran `driverAudioReads` from gates-lib.mjs in node over a scratch copy: bot_options.gd has 2 hits (`audio`) and bot_run.gd has 13 (`SimClock`), so that glob would turn gate 4's auditFree red. Every driver-preloaded file scores 0 for audio/beat, 0 for `weapon_driver._` and 0 for special_*/line_*/bay_pick key writes, so the wider set passes today. The same widening applies to bot_skill_bar_test `_scan_source` and the weapon_driver_test bot reach-in check if the reviewer wants symmetry. The minimum is the new file.

(b) For bot_cadence_band_test:135, there is an option that does not touch the driver's private `_cadence`: build two `BotCadence.new(_game, Intent.Scripted.new(), 19, {})` and compare `roll_window(null)` with `roll_window(SkillBand.make(\"expert\", 1, 19))`. The scout's `plain._cadence.roll_window(plain.band)` follows B8's `_driver._climber` precedent and is also acceptable. Pick one and name the other in the PR.

Leave everything else as the scout scoped it: `_graph_path`, the tree picks, the notes, the gate group, the affected.mjs hub pattern and the stale line citations.

**What the brief must carry.**
- GATE.md:84 applies, because this is a bot_driver change. Put posture_bands_test and posture_bands_reactor_test in the PR's focused set, and tell the Gate to rerun the bot shards and bands at stacking.
- The plain sketch:fast does not run bot-marked tests. Add one extra named call after the plain one: `npm run sketch:fast -- --test bot_skill_bar_test --test skill_band_test --test posture_bands_test --test posture_bands_reactor_test`. Named mode runs bot tests. Timings: bot_skill_bar 208 s, skill_band 226 s, posture_bands 706 s; posture_bands_reactor is solo with a 360 s cap and has no timing entry. Run it under nohup with `caffeinate -w`. The plain call's log will list the 9 bot-marked driver tests under 'bot shards'. Paste that list into the PR so the Gate's bot-shard rerun covers them.
- First run `npm run sketch:fast -- --base origin/entropy/gate --dry-run` and paste the selection into the PR. Do not quote the scout's estimate of 71 tests and 15-25 min. Expect about 57 non-bot driver referrers, bot_cadence_band_test by stem, the folder guards and canaries, and about 6 min of parallel time at width 16, plus the slot wait and import.
- For the before/after bot_run proof, the rows are in `<out>/bots.ndjson`, one JSON line per run. Compare with skill_band_test's IGNORED list minus `band`: ignore wall_seconds, run_id and comic_page. The flags `--table=park --gate=1 --ticks=9000` are the ones skill_band_test passes at lines 162-163. To exercise `_throw_hold`'s lob path and `_turret`, add a `--policy=completionist --pilot=pylon_engineer` pair and whichever pilot's weapon uses TRIGGER_LOB_SNAP. Check from each row that cadence_windows is above 0 for every trigger branch you claim is covered.
- Commit tools/bot_cadence.gd.uid. Lint L18 requires a .uid for every .gd under tools/, and it is made by the set-up's `import-stamp.mjs import`; B8 committed bot_climb.gd.uid.
- Source guards. If a guard reads the new file with a second hand FileAccess read, L19 still passes on its file-level baseline. If the writer moves bot_cadence_band_test:571 or bot_skill_bar_test:140 entirely onto SourceScan.text, that file stops offending L19. Its key must then be removed from scripts/sketch-lint.baseline.json in the same commit, or lint fails with 'no longer offends'. Prove each widened guard with sketch:lint.
- If the brief takes in LEAD-208 and LEAD-226 (better_plan a), name them as closed by B9. Scope the widening to the driver's preloaded tools scripts, never every tools/bot_*.gd: bot_options.gd and bot_run.gd have real audio and SimClock reads.
- Never edit sketches/core-loop/DESIGN-NOTES.md or project-guide/handoff/shared/structure-sweep/tools-tests.md: one is a log in scripts/ci/dated-records.json and the other is frozen. Leave the already-stale citations in SKILL-BAR.md:500 and 4-park_sinkhole.md:487 as a lead.
- Future selection note for the PR text. bot_driver.gd is a hub (66 tests name it), so sketch-fast's second-level pick skips it. A later change to tools/bot_cadence.gd alone will pick only tests that name it directly (the widened scans), bot_cadence_band_test by stem, and the folder guards. It will not pick skill_band_test or matchup_lab_driver_test. B8's bot_climb.gd has the same gap: 1 test names it. Record this as a lead together with the affected.mjs GODOT_HUB_PATTERN gap.
