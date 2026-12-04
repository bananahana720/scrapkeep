# Scope of unit T25, round 56

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T25: tree_bot_test's per-child time cap (LEAD-342), and making sketch:fast pick the four tree-pick tests when tools/bot_tree_picks.gd changes (LEAD-313)

**Why.** Both leads are confirmed in the code at 5cf175c1e.

LEAD-342: `tests/tree_bot_test.gd:24` sets `const TIMEOUT_S := 110.0`, and line 44 passes it with `ChildRuns.run(jobs, TIMEOUT_S, _parallel())`. Each child is `tests/trees/tree_bot_run.gd`, which extends `char_bot_test.gd` at a fixed 90 fps and stops on its own at `TICK_LIMIT := 90 * 100` ticks. So the wall cap only guards against a hang; it says nothing true about game behaviour.
- The CI logs show the cap sitting right at the children's normal run time. Of the last 60 ci.yml runs, three ran tree_bot_test on 4 vCPU, three children at a time:
  - B12 run 47377751313 failed in 275.8 s. Its seeds took 106, 110 (timed out), 110 (timed out), 79, 104 and 110 s.
  - The base timing run 47385510641 passed in 225.7 s.
  - The final B12 run 47395462235 passed in 180.7 s.
- The parent timeout is `timeout=300s`. The world_one pairs phase runs before the children and takes about 50 s on CI (inferred: 275.8 s total minus about 220 s of children).
- `_parallel()` runs two waves on 4 vCPU, so a cap high enough to stop the flake does not fit under 300 s. `MAX_TIMEOUT_MS` in `scripts/lib/godot-test-runner.mjs` allows a non-bot test 360 s at most.
- The Gate's own record of B12 shows the 110 s cap gave a false alarm: CI timed out, but the writer's measurements showed no slowdown.

LEAD-313: `selectTests` in `scripts/sketch-fast.mjs` follows `tools/bot_tree_picks.gd` only to `tools/bot_driver.gd`. 64 top-level tests name the driver, which is more than `HUB_TESTS = 25`, so the second step is skipped. Only the existing PATH_RULES entry "bot driver parts" fires, and it adds skill_band_test (a bots-shard test) and matchup_lab_driver_test.
- A node probe on a scratch copy printed `picked 25` with all four target tests NOT PICKED.
- The same probe with the proposed rule picked all four at tier 0 and left `tools/bot_climb.gd` unchanged.

The precedent is LEAD-255, fixed in commit 27bd08d85: a PATH_RULES entry plus a case in scripts/ci/selection-mutation.test.mjs. The unit is small and needs no Godot source outside one test file.

Overlap check:
- K9's files (src/combat/*, src/presentation/audio.gd, tests/unit/combat_helper_owners_case.gd) do not overlap this unit.
- T24 (tests/unit/bmb_seams_case.gd), C19, C20 and C21 (src/) do not overlap either.
- D11's guard could only overlap if it is written into scripts/sketch-fast.mjs or scripts/ci/selection-mutation.test.mjs, which I could not confirm from its one-line name. If it is, either unit can land first and the second rebases one hunk.
- T25 has no ordering need of its own.

**Files it would change.**
- sketches/core-loop/tests/tree_bot_test.gd
- scripts/sketch-fast.mjs
- scripts/ci/selection-mutation.test.mjs

**Searches it ran.**
- git grep -n -P 'bot_tree_picks' 5cf175c1e -- sketches/core-loop scripts: 2 hits. tools/bot_driver.gd:23 is the preload. scripts/challenge/gates-lib.test.mjs:490 is the driver-audit file list, which is not selection.
- git grep -l -F 'res://tools/bot_driver.gd' 5cf175c1e -- sketches/core-loop: 84 files, 64 of them top-level tests/*.gd (more than HUB_TESTS = 25). late_offer_test, tree_bot_test and bot_cadence_band_test are among them; seed_replay_test is not.
- git grep -c -P 'tree_picker|BotTreePicks' 5cf175c1e -- sketches/core-loop: bot_cadence_band_test 23, late_offer_test 11, tree_bot_test 8, tests/trees/tree_bot_run.gd 2, tools/bot_driver.gd 13, tools/bot_run.gd 3, tools/self_play.gd 3, tools/alpha_capture.gd 1.
- git grep -l -F 'res://tests/trees/tree_bot_run.gd' 5cf175c1e -- sketches/core-loop: 2 files (seed_replay_test.gd and tree_bot_test.gd).
- git grep -n -P '110 s|TIMEOUT_S' 5cf175c1e -- tests/tree_bot_test.gd tests/seed_replay_test.gd: tree_bot_test.gd:15, :24 and :44, and seed_replay_test.gd:14 and :21 (the same 110 s cap on the same child script, 2 at once, default 180 s parent timeout).
- git grep -n -P 'GODOT_HUB_PATTERN' 5cf175c1e -- scripts: scripts/ci/affected.mjs:14 and :63. It sets only the CI shard count, not test selection, so leave it.
- git grep -n -P 'bot driver parts|PATH_RULES' 5cf175c1e -- '*.md' '*.mjs': no page lists the rule entries one by one (AGENTS.md mentions PATH_RULES only in general), so no doc edit is needed.
- node probe (scratch copy, selectTests on buildIndex): tools/bot_tree_picks.gd picks 25 tests, none of the four. tools/bot_driver.gd picks 123 tests, the three that name it at tier 1, but not seed_replay_test. With the proposed rule, all four are picked at tier 0.
- gh run view --log over the last 60 ci.yml runs: three runs ran tree_bot_test (figures in 'why'). On a pass, CI prints only the total; per-seed seconds appear only on a red.
- scripts/sketch-fast.timings.json (Mac): tree_bot_test 30500 ms, seed_replay_test 23500, bot_cadence_band_test 11479, late_offer_test 1800. None of the four is a '# smoke: bots' test, so all four run in the local and CI fast lanes.

**Parts.**
- **1. tree_bot_test cap from the batch's own budget (LEAD-342).** In sketches/core-loop/tests/tree_bot_test.gd, run all six children in one wave under a cap that fits the test's own time limit:
- Line 44: `ChildRuns.run(jobs, TIMEOUT_S, _parallel())` becomes `ChildRuns.run(jobs, TIMEOUT_S)`. `parallel` defaults to 0, so every child starts together, the same call this test made before b10cb16fa.
- Line 24: `TIMEOUT_S := 110.0` becomes `240.0`.
- Delete `_parallel()` and its two comment lines (108 to 110).
- Line 1: the smoke header becomes `# smoke: solo timeout=360s (six bot children at once at a fixed 90 fps)`.
- Delete the stale sentence from line 13 ('At most one fewer than') through line 15 ('...main and stage alike).'). Line 13 then ends at 'the ticks are the real game's.' This truncates an existing comment and adds no words; say so in the PR text so the added-comments judge is expected to list it.

The budget: 360 s parent ≥ about 50 s pairs phase on CI + 240 s for the one wave + boot margin. On the Mac and the PC the wave is already six at once; the cap rises from 110 to 240 s, which covers a busy Mac.

Evidence the writer must gather and put in the PR text:
- (a) Mac, base vs head: three idle direct runs of res://tests/tree_bot_test.gd, plus two run while the plain sketch:fast call's lanes are busy. Use HOME set to a scratch folder and $GODOT_BIN --headless --path sketches/core-loop --script, timed with /usr/bin/time. Report every '[seed N random branch] ... in X s' line and the total.
- (b) CI: the draft PR's own CI run picks tree_bot_test at tier 0 because the file changed. Record its 'PASS tests/tree_bot_test.gd exit=0 Ns' total, then rerun the job once for a second reading.
- Accept only if the slowest Mac child is ≤ 160 s (cap / 1.5) and both CI totals are ≤ 300 s.
- Fallback if CI exceeds 300 s: keep `_parallel()` and set the cap to `300.0 / ceili(float(SEEDS.size()) / parallel)`, which is 150 s on 4 vCPU and 300 s on the Mac, still under timeout=360s.

Why not 'fewer seeds per process': it adds a test file, and the cap problem stays. Why not a fixed measured cap with the two waves kept: on 4 vCPU, 50 + 2 × cap must stay ≤ 360, which leaves at most about 150 s per child.

Commit on its own.
- **2. PATH_RULES entry for the tree picker (LEAD-313).** In scripts/sketch-fast.mjs, add one PATH_RULES entry right after 'bot driver parts' (line 158):
`{ name: "bot tree picks", match: /^tools\/bot_tree_picks\.gd$/, tests: ["tests/late_offer_test.gd", "tests/tree_bot_test.gd", "tests/bot_cadence_band_test.gd", "tests/seed_replay_test.gd"] }`
This picks the four tests at tier 0, so CI's `--budget 120` never defers them.

Two other ways I weighed:
- `# fast-lane sources: res://tools/bot_tree_picks.gd` header lines in late_offer_test.gd, bot_cadence_band_test.gd and tests/trees/tree_bot_run.gd (the last covers tree_bot_test and seed_replay_test). This picks them only at tier 1 or 2, which CI's 120 s budget defers.
- Adding the four tests to 'bot driver parts'. This is less code, but every tools/bot_*.gd change, including bot_run.gd and bot_options.gd, would then pay tree_bot_test's 3 to 4.6 minutes on CI.

The new entry follows LEAD-255's precedent. Commit on its own.
- **3. Selection-mutation guard (node test).** In scripts/ci/selection-mutation.test.mjs, after the 'bot driver preloads' case (lines 304 to 323), add one case: `selectTests(buildIndex(sketchDir), ["tools/bot_tree_picks.gd"]).picked` must hold all four tests at tier 0, asserted with `deepEqual` on the list of tests that are missing or not tier 0, which must be `[]`. Add no comments.

Planted control: with the new rule taken out, the case fails, naming the four tests. Put it back and the case passes. Show both in the PR text. Commit together with part 2 or right after it.

**Left, with reasons.**
- tests/seed_replay_test.gd's own 110 s cap (line 14): two children at once under the default 180 s parent timeout, and no flake recorded. The new rule now runs it on CI for tree-pick changes; if it goes red there, that is a new lead, not this unit.
- A tools/bot_driver.gd change does not pick seed_replay_test. selectTests' testsReaching follows only top-level tests, so the path through the non-top-level tests/trees/tree_bot_run.gd (which extends tests/char_bot_test.gd) is never walked. This is a general G41-style gap; file it as a new lead rather than widening this unit.
- tools/bot_run.gd, tools/self_play.gd and tools/alpha_capture.gd also read tree_picker. Their tests are outside LEAD-313's four; leave them.
- scripts/ci/affected.mjs GODOT_HUB_PATTERN: it sets the CI shard count only, not selection.
- ChildRuns.run gets no budget_s parameter: one wave plus one constant does the job without widening its interface.
- SMOKE_TIME_SCALE scales the parent timeout but not the child cap. This predates the unit and the cap now has headroom.

**Done looks like.** The unit is done when all of these hold:
- `git grep -n -P 'TIMEOUT_S := 110|_parallel|106 to 122|110 s child cap' -- sketches/core-loop/tests/tree_bot_test.gd` prints nothing.
- Line 1 of tree_bot_test.gd reads `timeout=360s`.
- The node probe `selectTests(buildIndex(...), ['tools/bot_tree_picks.gd'])` shows late_offer_test, tree_bot_test, bot_cadence_band_test and seed_replay_test at tier 0, and `tools/bot_climb.gd` picks the same tests as before.
- The new selection-mutation case passes, and it fails with the rule taken out (planted control shown).
- The PR text carries the Mac per-seed readings (3 idle, 2 loaded, base and head) and two CI totals for tree_bot_test, all within the acceptance figures in part 1.
- No game, tuning or test expected value changed. No package.json edit.

**Focused tests.**
- node --test scripts/ci/selection-mutation.test.mjs
- node --test scripts/sketch-fast.test.mjs
- Direct Godot runs of res://tests/tree_bot_test.gd with HOME set to a scratch folder, 3 idle and 2 under load, base and head, keeping the per-seed seconds
- npm run sketch:fast -- --base origin/entropy/gate (one plain call; picks tree_bot_test at tier 0 because it changed)
- npm run sketch:fast -- --test seed_replay_test --test late_offer_test --test bot_cadence_band_test --base-check (one extra call; the plain call will not pick them because bot_tree_picks.gd itself is unchanged)
- npm run sketch:lint
- npm test
- npm run lint:js
- node scripts/ci/format-changed.mjs --base origin/entropy/gate

**Risks.**
- Running six children at once on 4 vCPU reverses b10cb16fa's switch to three at a time. That switch was forced by the 110 s cap, not by a wrong result, but the six-at-once figure (106 to 122 s a child, w33 gate) predates the game's growth since 10 Nov. If today's CI total goes past 300 s, use the fallback in part 1 (keep _parallel, cap = 300 / waves).
- On CI, a passing run prints only the test's total, so the CI evidence is two totals plus the inferred pairs phase (about 50 s), not per-seed seconds.
- Shortening the comment on line 13 shows as an added comment line to added-comments.mjs. The PR text must say it only removes words.
- The tier 0 rule makes every tools/bot_tree_picks.gd change run tree_bot_test on CI, about 3 to 4.6 minutes. That cost is intended and applies only to that one file.
- The cap no longer doubles as a slow-change alarm. The in-game TICK_LIMIT (100 s of game time) and the timeout=360s whole-test limit remain the guards; the PR text should say so.

**Not settled.**
- Today's per-child time with six at once on a 4 vCPU CI runner (last reading 106 to 122 s, w33), and the exact length of the pairs phase on CI (inferred about 50 s, not measured).
- LEAD-342's 'one of six seeds can pass the cap on a busy Mac': I found no log of it in PR 1467's body or comments, so the size of the Mac's slowdown under load is not settled.
- Whether D11's guard lands in scripts/sketch-fast.mjs or scripts/ci/selection-mutation.test.mjs. If it does, the overlap is one hunk and either unit can go first.
- Whether the Gate prefers widening 'bot driver parts' (fewer lines, more CI time on every bot part) over the dedicated rule. This plan takes the dedicated rule.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- sketches/core-loop/tests/seed_replay_test.gd has never run on CI, so the scope is wrong that it has 'no flake recorded'. In all three B12 CI runs the scope cites, it was among the tests deferred past the budget: the logs print 'selected 25 tests (1 solo) [shard 1/2] ... 50 past the budget go to the staging full gate' and 'selected 24 tests ... 55 past the budget', and no seed_replay line appears (gh run view --log, grep for 'PASS|FAIL tests/seed_replay' printed 0 lines in 47377751313, 47385510641 and 47395462235). The new tier-0 rule would run it on CI for the first time. I ran a node probe of plan() with the proposed rule on a scratch copy, budget 120 s and width 4. It printed 'parallel has seed_replay true'. seed_replay_test has no smoke header, so it is not solo: it runs two tree_bot_run children with the same 110 s cap (line 14, and line 21 `ChildRuns.run(jobs, TIMEOUT_S, 2)`) inside the 4-wide parallel lanes on a 4 vCPU runner. On CI the same child takes 65 to more than 110 s even with three at once and nothing else running (the Gate's record says 2 to 4 of 6 seeds hit 110 s), and bot_cadence_band_test runs 62 to 92 s on CI against 11.5 s on the Mac. So the next PR that changes tools/bot_tree_picks.gd will likely go red on CI on seed_replay_test's child cap. That is the same flake LEAD-342 describes, brought onto CI by this unit's own rule.
- No other caller or pin breaks. These searches came back clean. `git grep -n -P '_parallel\b|ChildRuns\.run\('` finds tree_bot_test's _parallel only at lines 44 and 110 (posture_bands_swarm_test has its own). `git grep -n -P 'get_processor_count'` hits no ratchet or pin on the tree_bot_test site. `git grep -n -P 'timeout=\d+s'` over scripts finds only synthetic headers in sketch-smoke.test.mjs and sketch-nightly.test.mjs, none for tree_bot_test. No test asserts on PATH_RULES length, map or index (0 hits). The node tests that name skill_band_test, matchup_lab_driver or tools/bot_ are only the bot-driver-preloads case and gates-lib's driver audit, which the new rule does not change. sketch-nightly.mjs:71 adds tree_bot_test to soloScripts by name, and that is unaffected. In scripts/ci/dated-records.json, 0 entries match sketch-fast, selection-mutation, tree_bot or seed_replay. CONTRACTS.md:672 and DESIGN-NOTES.md:666 say only that children run 'in parallel', which stays true.

**Claims in the scope that are wrong.**
- 'seed_replay_test ... no flake recorded': it has none because it has never run on CI; it was deferred past --budget 120 every time (see missed_callers). So 'leave it, a red is a new lead' leaves a red this unit's rule makes likely.
- 'Of the last 60 ci.yml runs, three ran tree_bot_test ... B12 run 47377751313 failed': this undercounts. STRUCTURE-SWEEP.md line 474 says 'CI timed tree_bot_test out three times with B12 (two to four of six seeds hit the 110 s cap)'. `gh run view` shows only the latest attempt of a run, so reruns are hidden. With three at once, CI children routinely pass 110 s, and their true times are unknown.
- 'The Gate's own record of B12 shows the 110 s cap gave a false alarm' is half right. Line 479 (B12 landed) says the writer's measurements showed no slowdown. But line 474, the Gate's earlier call, said 'its writer fixes the cost without raising the cap'. The brief should cite line 479 and LEAD-342, and say the Gate is now deliberately raising the cap.
- Minor: the scope says only line 13 of the comment shows as an added comment line. Line 1 changes as well, but it is a '# smoke:' machine-read header, which scripts/lib/comment-lines.mjs:14-16 classifies as such, so it is allowed under writer rule 5. Only the truncated prose line 13 needs the PR-text note.

**Overlap with the unit in flight.**
- None at the file level. K9 touches src/combat/{chaser,dunk,line_cutter,prop_crew,ultimate}.gd, src/presentation/audio.gd and tests/unit/combat_helper_owners_case.gd. T24 owns tests/unit/bmb_seams_case.gd. C19, C20 and C21 are in src/.
- D11's guard is not in scripts/sketch-fast.mjs or scripts/ci/selection-mutation.test.mjs. The stage-page citation guard that D7 and D10 built is sketches/core-loop/tests/unit/code_citations_case.gd: D10's merge 4f5e60bb5 touched it and the stage pages only. The scope's open question is settled, there is no overlap, and T25 has no ordering need.

**The plan the check recommends.** Keep parts 1 to 3 as scoped and add part 1b, so the new rule does not bring a known flake onto CI. In sketches/core-loop/tests/seed_replay_test.gd:
- Insert `# smoke: solo timeout=300s` as line 1. It is a machine-read header, which writer rule 5 allows.
- Raise TIMEOUT_S from 110.0 to 240.0, so its two children run alone after the lanes and under the same cap as tree_bot_test.
- Delete nothing else. Its line 8-9 comment ('Both children run at once, so this test's wall time is one child's') stays true.

Because the file changes, this PR's own CI picks seed_replay_test at tier 0. That gives the CI reading the plan otherwise lacks, at no extra cost.

The cheaper option is TIMEOUT_S 170 with no header, under the default 180 s parent. I would not take it: in a 4-wide lane the children share cores with other Godot lanes, and 170 s is not clearly enough.

For part 1, keep one wave at 240 s with timeout=360s. Deleting _parallel and its comment removes code. b10cb16fa measured six at once about 1.4 times slower per child than three at a time (122 s against 82 s), so today's CI children would take roughly 155 to 200 s against a 240 s cap. That is thin. Make the acceptance rule three CI readings, not two, and keep the scoped fallback: keep _parallel, cap = 300 / waves.

Check the budget: on a bot_tree_picks change, CI then runs tree_bot_test (about 230 to 300 s) and seed_replay_test (about 110 to 150 s) one after the other, plus the lanes. That stays well inside check-budget's 900 s for godot-affected.

**What the brief must carry.**
- Add sketches/core-loop/tests/seed_replay_test.gd to the files the unit owns. Change it as part 1b: insert `# smoke: solo timeout=300s` as line 1 and raise TIMEOUT_S from 110.0 to 240.0; delete nothing else. Reason, for the PR text: the new tier-0 rule puts it on CI for the first time. It was deferred past --budget 120 in every B12 CI run, and in the 4-wide parallel lanes its two children would hit the 110 s cap the way tree_bot_test's did.
- Record the CI evidence from this PR: seed_replay_test's 'PASS tests/seed_replay_test.gd exit=0 Ns' total, alongside tree_bot_test's. Both run at tier 0 because both files change. Rerun the job to get three readings, not two, because CI runner speed varies about 1.5 times (the same tree_bot_test passed in 180.7 s on one run and 225.7 s on another). Accept only if every tree_bot_test total is 300 s or less and every seed_replay_test total is 200 s or less.
- Cite the Gate's records in the PR text: STRUCTURE-SWEEP.md line 479 (B12 did not slow the runs) and LEAD-342. Say that the cap is a hang guard and that TICK_LIMIT (char_bot_test.gd:22, 90 * 100 ticks) bounds the game. The earlier call on line 474, 'without raising the cap', was about B12's cost, not this lead.
- The verified figures to plan with:
- MAX_TIMEOUT_MS is 360000 (scripts/lib/godot-test-runner.mjs:66), so timeout=360s is the ceiling.
- sketch:fast runs solo tests one at a time after the parallel lanes (scripts/sketch-fast.mjs, lines 2249 to 2256). On CI, tree_bot_test's six children therefore have the 4 vCPU runner to themselves.
- ci.yml sets no SMOKE_TIME_SCALE.
- Selection-mutation case (part 3): one deepEqual on the list of the four tests that are missing or not at tier 0, which must be []. A node probe with the rule inserted after 'bot driver parts' printed tier 0 for all four ('picked 29'), and tools/bot_climb.gd picked the same set as before ('climb same: true'). Without the rule, tools/bot_tree_picks.gd picks 25 tests and none of the four. Show the planted control: the case fails with the rule removed and passes once it is put back.
- Focused runs: the plain `npm run sketch:fast -- --base origin/entropy/gate` now picks tree_bot_test and seed_replay_test, because both changed. The extra call needs only `--test late_offer_test --test bot_cadence_band_test --base-check`. Mac direct runs of both changed tests, base and head, 3 idle and 2 under load, with HOME set to a scratch folder; keep the per-seed and per-launch seconds.
- The PR text must say that line 13 of tree_bot_test.gd is only cut short (words removed, none added), and that the two line-1 changes are '# smoke:' headers that tools read.
