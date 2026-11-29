# Scope of unit T8, round 39

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T8: two Linux-flaky checks read the same on a busy machine (machine_fx_test "a long pop beside the camera is held to the view"; char_movement_test "shove through hit-stop", LEAD-176)

**Why.** Both checks fail because of frame timing, not because the game is wrong. Each fix is a few lines in one test file and touches no src.

(1) machine_fx_test is listed red on main in KNOWN-FAILING.tsv: Linux reads 0.79 to 0.85, the Mac reads 0.90. The test takes its reading inside `await process_frame`. That resumes at the start of a frame, after the frame's physics ticks and before any node's _process. On every physics tick the ChaseCamera's SpringArm3D rewrites the camera mount's distance; chase_camera.gd:112-114 says so. `arm.spring_length` eases in _process (line 387) and only takes effect at the next tick, and the arm's sphere cast can shorten or release it. MachineFx re-fits each word in its own _process (machine_fx.gd:806 -> _draw_word:358 -> _fit:391), which runs after the camera's _process. The camera is added in game.gd:209 and presentation in game.gd:304, and no process_priority is set anywhere, so the drawn frame always matches the fit. The reading, though, pairs the last frame's `label.scale` with a camera that this frame's ticks have already moved.

On the Mac, hundreds of frames a second run against 90 Hz physics, so most frames hold no tick and the reading is 0.900. On a loaded Linux runner every frame holds at least one tick. A reading of 0.79 is 0.9 x 8/9.1, which means the arm grew about 1.1 m at the 8 m depth where the pop is stamped.

Ruled out:
- Font metrics: `width_px` is computed once at the stamp and used by both the fit and the reading, so it cancels. The pop is about 1.5 to 2.2 times wider than its room at 8 m, so the clamp applies with any font.
- Viewport size: the fit's room and the reading both divide by the same visible rect (1600x900, canvas_items, keep).
- The slam: it reads high, not low, and the settle loop exits by the word's own clock, so t > WORD_SLAM.
- Word movement: `_below_top` and the leave drift move the label, not `slot["at"]`, which both the fit and the reading use.
- FOV, shake and kick: they are set in the camera's _process before the fit, so they do not lag.

(2) LEAD-176: `_queue_shove` runs on physics tick Q, and `_shove_now` runs in the next idle frame. If a stall packs ticks Q to Q+3 into one engine iteration, `_shove_end` runs before `_shove_now`. It then writes dv into a throwaway dict, because `_shoves.get(label, {})` does not insert. `_shove_now` stores a dict with no dv, and `_check_shove` reads NAN. The result is always red, never green by mistake.

**Files it would change.**
- sketches/core-loop/tests/machine_fx_test.gd
- sketches/core-loop/tests/char_movement_test.gd

**Searches it ran.**
- git show 3080ace8a:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -n -i -P 'T8|machine_fx|LEAD-176|char_movement' -> 5 rows: VF-02 landed, VF-06 'in flight E2' (E2 is already merged at 3080ace8a), VF-13 landed, LEAD-160 landed, LEAD-174 open, LEAD-176 open. No pool row exists for the machine_fx flake; a second grep for 'long pop|view.s height|Linux|flak' found no relevant row either
- git show 3080ace8a:project-guide/handoff/KNOWN-FAILING.tsv -> machine_fx_test row: kind red, check 'a long pop beside the camera is held to the view', owner coordinator. No row for char_movement_test
- git grep -n -P 'long pop|held to the view|0\.85' 3080ace8a -- sketches/core-loop/tests/machine_fx_test.gd -> 1 hit, line 163. The reading loop is lines 154-161 and the settle loop is lines 150-152
- git grep -n -P 'WORD_|func word|func _draw_word|func _free_spot|_words|width_px|func _process|_clock|pixel_size|fit|view' 3080ace8a -- sketches/core-loop/src/presentation/machine_fx.gd -> WORD_SLAM 0.06 (line 82), WORD_FIT 0.9 (85), word() 288, _free_spot 331, _draw_word 352, _below_top 375, _fit 391, _process 766 (the per-word redraw is at 800-806)
- git grep -l -P 'Camera3D\.new\(\)|extends Camera3D' 3080ace8a -- sketches/core-loop/src -> 8 files; src/movement/chase_camera.gd is the game camera
- git grep -n -P 'process_priority|process_physics_priority' 3080ace8a -- game.gd presentation.gd machine_fx.gd chase_camera.gd src/movement -> 0 hits
- awk over game.gd lines 150-310 -> _ready adds the camera at line 209 and presentation at line 304, so the camera processes first
- git grep -n -P 'camera\.cam\.|\.cam\.fov|cam\.fov\s*=|camera\.(arm|spring)|\.spring_length' 3080ace8a -- sketches/core-loop/src -> chase_camera.gd is the only writer of the game camera's fov and spring_length (lines 107, 118, 387, 412). dev_lens.gd:249 and build_read.gd:52 set their own cameras; juice, player_fx and vfx only read it
- git grep -n -P 'fixed-fps|...' 3080ace8a -- scripts/lib/godot-test-runner.mjs and scripts/sketch-fast.mjs -> fixed fps comes only from a '# smoke: ... fixed-fps=N' marker. machine_fx_test's marker is '# smoke: solo', so it runs at an unlocked frame rate. project.godot: 1600x900, stretch canvas_items, physics 90 Hz
- git grep -n -P '_draw_word|_fit\(' 3080ace8a -- sketches/core-loop -> MachineFx._draw_word is called only at machine_fx.gd:318 and :806, and no test calls it
- git grep -o -h -P 'fx\._[a-z_]+' 3080ace8a -- sketches/core-loop/tests/machine_fx_test.gd | sort | uniq -c -> 15 lines already reach 8 private members (_cables, _clock, _follows, _queue, _thin, _windups, _word_next, _words)
- flast_guard.gd static func info -> a pure multiply, so an extra redraw has no side effect
- git grep -n -P 'machine_fx_test|char_movement_test' 3080ace8a -- sketches/core-loop scripts .github registry.d -> no pin on either file's text. The hits are timings json, sketch-fast test names and design docs. rivet.md:352 cites char_movement_test.gd:232-255, which is already stale (it points at _check_rebound and _sprint_start)
- git grep -n -P 'shove|_shove_end|hit-stop|hit_stop|time_scale' 3080ace8a -- sketches/core-loop/tests/char_movement_test.gd -> steps at lines 98-102 (the hit-stop shove start is step index 13), functions at lines 317-353
- git grep -n -P '_between_frames' 3080ace8a -- sketches/core-loop/tests/char_movement_test.gd -> 4 lines (55, 140-142, 327)
- player_ball.gd:568 shove_now -> it sets velocity directly (set_velocity_now(state.velocity + dv)) and does not depend on delta
- test_batch_driver.gd lines 159-160 and 321-322, test_batch_shim.gd lines 15-22 -> in a warm batch, _physics_process and _process are renamed and still called once per tick and once per frame, so the guard behaves the same there

**Parts.**
- **machine_fx_test: read the word as drawn for the camera being read.** In sketches/core-loop/tests/machine_fx_test.gd, in the reading loop (`for slot in fx._words:`, line 154), add one line right after `if not label.visible:` / `continue` (lines 156-157), before `var at: Vector3 = slot["at"]`:

		fx._draw_word(slot)

Nothing else changes: not the label, not the bounds (WORD_FIT + 0.01, WORD_FIT - 0.05, scale < 1.1), not the far-word check, and no comment. The reason goes in the pull request text.

The redraw re-fits `label.scale` under the camera the test is about to read, so the reading becomes WORD_FIT/1 = 0.900 on every machine. It runs at the same point of the word's life: t is not advanced and t > WORD_SLAM, so there is no slam. It still fails if `_fit` stops clamping (scale stays 1.1 and the reading is about 2), if the room's share changes, or if `_draw_word` stops applying the fit after the slam.

Alternatives weighed:
- `await create_timer(0.0).timeout` after the settle loop. SceneTree timers fire after every node's _process in the same frame, so the test would read the rendered state through the real per-frame path with no private call. It rests on an engine order that a reader cannot see in the code and would want a comment, so it is the second choice.
- Freezing the camera by disabling ChaseCamera's process and the arm's internal physics. More lines, two reaches into the camera, and a restore. Rejected.

Mac proof (the writer cannot run Linux):
(a) Run the unchanged test directly. Start the command with the DEVICES.md Mac `export` line, then: HOME="$PWD/artifacts/local/mac-home" "$GODOT_BIN" --headless --path sketches/core-loop --script res://tests/machine_fx_test.gd. Record the `[a long pop ...]` line; expect about 0.90.
(b) Temporary plant, never committed: after the settle loop add `cam.global_position += cam.global_basis.z` (the camera 1 m back, the shape Linux sees). Unchanged test plus plant: FAIL with pop[0] about 0.80. Fixed test plus plant: PASS at 0.900. Revert the plant.
(c) Slow frames with no edit: run both versions with `--fixed-fps 15` added (6 physics ticks a frame at 90 Hz, like a loaded runner). The fixed test must read 0.900. The unchanged one should drift off 0.900, but it may stay green if the camera is still at that moment; then (b) is the proof. Read only the target line, because frame-count waits elsewhere in the test may behave differently at 15 fps.
(d) Linux: the PR's CI Godot job picks machine_fx_test, because the changed test names itself. A green there prints 'listed as red on main but passed here'.
- **char_movement_test: count steps only after the queued shove has run (LEAD-176).** In sketches/core-loop/tests/char_movement_test.gd, at the top of `func _physics_process(_delta: float) -> bool:` (line 123), add:

	if _between_frames.is_valid():
		return false

While a between-frames call is queued, the step machine counts no tick. `_shove_end` therefore always reads exactly 3 ticks after `_shove_now` ran, however many ticks a stall packs before the idle frame. On a run with no stall, the idle frame runs before the next tick, `_between_frames` is already empty, and tick counts and numbers do not change. `delta` read in `_shove_now` is still the hit-stop tick's, because Engine.time_scale stays HIT_STOP_SCALE until `_shove_now` resets it. During the extra ticks the ball's x velocity is 0 after the reset, and only x is compared. The same guard covers the normal shove. `_between_frames` is set only by `_queue_shove` (line 327), so no other step is touched.

Alternatives weighed:
- Make `_shove_end` itself wait, as LEAD-176 words it. That needs the step runner to accept a 'not yet' from step[2], which is more code.
- Call `_shove_now` from physics. That changes what the check pins (a shove made between frames while the last physics delta is the hit-stop one). Rejected.

Mac proof, a temporary plant that is never committed: in `_process` add `if _index == 13 and _ticks == 5: OS.delay_msec(80)`. Step 13 is the hit-stop shove start, and an 80 ms stall in the idle frame before the queue tick makes the next iteration run about 7 ticks, starting at the queue tick (the cap is 8). Unchanged test plus plant: `[shove through hit-stop] ... nan ... -> FAIL`. Fixed test plus plant: PASS with the same numbers as an unplanted run. Run it directly with HOME="$PWD/artifacts/local/mac-home" "$GODOT_BIN" --headless --path sketches/core-loop --script res://tests/char_movement_test.gd, then revert the plant.
- **Checks.** One plain `npm run sketch:fast -- --base origin/entropy/gate` after the last commit; it picks both changed tests. Also `npm run sketch:lint`. No scripts/ or Markdown change, so no npm test and no check:docs. Paste into the PR text the readings from the plant runs, before and after, plus the reverted-plant diff check: the final diff is 3 added lines in 2 files.

**Left, with reasons.**
- src/presentation/machine_fx.gd and src/movement/chase_camera.gd: unchanged. The game draws each word fitted to the camera as rendered, so there is no player-visible fault. The lag exists only at the test's reading point, which no frame draws.
- project-guide/handoff/KNOWN-FAILING.tsv, the machine_fx_test row: the coordinator owns the file (GATE.md). It removes the row by its own PR once main reads the check green on Linux (CI or the PC). The writer does not edit it.
- LEAD-176's other two items (the lazy-operator-cache quirk note in src/presentation/audio.gd, and the headless-mouse note in tests/start_card_pointer_test.gd) belong to the comment codemod, not to T8. The row cannot be marked landed whole; the coordinator splits it or keeps it open.
- sketches/core-loop/design-v3/pilots/rivet.md:352 cites char_movement_test.gd:232-255, which is already stale; the 2 added lines shift it further. Record it as a doc lead and do not edit it here.
- posture_bands_mind_test, the other Linux red in KNOWN-FAILING: it is a Mac-only pin in the posture tests owned by the in-flight bot-driver unit. Out of scope.
- LEAD-174 (MachineFx fallbacks when the band or font is missing): unrelated; leave it open.
- No pool row exists for the machine_fx flake. The coordinator adds one, or records it in T8's units.tsv row at landing.

**Done looks like.** Two commits on the writer's branch, each with its own plain message. tests/machine_fx_test.gd gains `fx._draw_word(slot)` in the reading loop, and tests/char_movement_test.gd gains the 2-line `_between_frames` guard at the top of `_physics_process`. No other file changes, no threshold or label changes, no comment added.

On the Mac:
- Both tests pass unplanted.
- The camera-move plant turns the old machine_fx check red (about 0.80) and leaves the new one green (0.900).
- The `--fixed-fps 15` readings of both versions are reported.
- The 80 ms idle-stall plant turns the old shove check red (NAN) and leaves the new one green with unplanted numbers.
- All plants are reverted.

One plain `sketch:fast --base origin/entropy/gate` and `sketch:lint` pass. The PR's Linux CI reads 'a long pop beside the camera is held to the view' green, or the PR says it did not run.

**Focused tests.**
- sketches/core-loop/tests/machine_fx_test.gd
- sketches/core-loop/tests/char_movement_test.gd

**Risks.**
- The redraw form no longer observes that MachineFx._process re-fits every frame. The old form observed that only when the camera moved, which is the flake itself. If a future change made the camera process after MachineFx, the rendered word would lag a frame and this check would not catch it; the timer form would. A reviewer may prefer the timer form.
- Calling the private `_draw_word` from the test may draw a review note. The file already reaches 8 private MachineFx members on 15 lines, and no lint rule forbids it in tests.
- `--fixed-fps 15` changes frame-count waits elsewhere in machine_fx_test (for example `_frames(2)`), so other checks may read differently in that run. Only the target line counts as evidence.
- The plants must not be committed. The reviewer should see exactly 3 added lines.
- The Godot ordering this rests on (process_frame resumes an awaiting coroutine before every node's _process; physics ticks run before the idle step in each iteration) comes from the engine docs and source as I know them, not from a run here.

**Not settled.**
- Which camera motion Linux sees: the `spring_length` ease (the ball moving or falling, so the arm targets 10.5 or 12 m) or the SpringArm3D's cast releasing. A read-only survey cannot tell, and the fix does not depend on it. A writer can log `game.camera.arm.get_hit_length()` and the word's depth at the last draw and at the reading under `--fixed-fps 15` if a reviewer asks.
- Whether `--fixed-fps 15` reproduces the old red on the Mac. It depends on whether the camera is moving at that moment of the deterministic run; the camera-move plant is the guaranteed proof.
- Whether the reviewers accept the private redraw or want the `create_timer(0.0)` form, which keeps the real per-frame path but rests on an engine order that would want a Godot-quirk comment.
- How the coordinator records LEAD-176 when T8 lands only its shove item, and where the machine_fx flake gets a pool row.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- Lint rule L1 bans `create_timer` in every test file. The rule is at scripts/sketch-lint.mjs:70-83 (the wallClock regex includes `\bcreate_timer\b`), and lintSketch runs it over every tests/*.gd at lines 2071-2073. Its baseline, scripts/sketch-lint.baseline.json, has 15 L1 keys and neither test is one of them. `git grep -n -F 'create_timer' 3080ace8a -- sketches/core-loop/tests` prints 0 lines. So the scope's second choice, `await create_timer(0.0).timeout`, fails `npm run sketch:lint`. The same rule flags the planned `OS.delay_msec(80)` plant, which matters only if lint runs while the plant is still in.
- machine_fx_test is the only check that a word settles after its slam. `git grep -n -P 'WORD_SLAM|WORD_FIT|_draw_word|held to the view|keeps its size' 3080ace8a -- sketches/core-loop scripts` finds no test file except machine_fx_test.gd (lines 146, 150, 163, 164); the other hits are design docs and src. Settling happens only because MachineFx._process redraws each live word (machine_fx.gd:800-806). If the test calls `fx._draw_word(slot)` itself, both word checks pass even when that per-frame redraw is gone.
- The writer's command rule versus the planned proof commands. STRUCTURE-SWEEP 'Rules for every writer' says: one plain command, no variable set and then used in the same command. The scope's direct runs are `HOME="$PWD/..." "$GODOT_BIN" ...` after the DEVICES.md export line, which itself sets GODOT_BIN (DEVICES.md:22). That is exactly a variable set and used in one command, and it can stall the writer on a permission prompt. The direct Godot runs belong in a small script under artifacts/local/ that uses literal paths, run by name.
- Confirmed harmless: when a test that KNOWN-FAILING.tsv lists as red passes, scripts/known-failing.mjs:313-341 only logs 'listed as red on main but passed here'. Nothing fails, so the writer does not need to edit the ledger. No other text or line-number pin exists on either test. `git grep -n -P 'char_movement_test|machine_fx_test' 3080ace8a -- .` (with both test files excluded) prints 25 lines: survey pages, timings json, sketch-fast.test.mjs test names and design docs. Only rivet.md:352 cites line numbers, and it is already stale.

**Claims in the scope that are wrong.**
- Claimed: the redraw form changes nothing else ('Nothing else changes: not ... the far-word check'). Wrong: `fx._draw_word(slot)` runs on every visible slot, so the input to 'a short word far off keeps its size' also becomes a redraw the test forces, not what the game's frame left.
- Claimed: the redraw form still fails on every regression that matters. Wrong: it no longer fails if MachineFx._process stops redrawing words after the stamp. The stamp draws at t=0 with the 1.6x slam (machine_fx.gd:358-360). If no later frame redraws, the old check reads about 1.44 for the pop and 1.6 for TONK, which is red. The new form's own redraw turns that green. The risk list names only a camera-order change. So the plan weakens the only pin on the slam settling, which breaks the 'no test weakened' rule.
- Claimed: the timer form is the second choice because it rests on an engine order and would want a comment. Wrong reason: lint L1 forbids `create_timer` in tests (see missed pins), so that form cannot land at all. Also, the engine order it rests on is documented in the SceneTreeTimer class reference: a timer is processed after every node's _process in the frame.
- Claimed: 'On the Mac, hundreds of frames a second run against 90 Hz physics, so most frames hold no tick.' Likely wrong. In headless mode the display server cannot draw, so Godot sleeps the low-processor delay every frame (6900 us by default; project.godot sets neither it nor max_fps). That holds the loop to about 145 fps on both machines unless `--fixed-fps` is passed, so roughly 60% of Mac frames also hold a tick. The Mac's exact 0.900 then most likely means the camera is not moving at that moment on the Mac. Linux differs in what the camera does then, not only in how many ticks a frame holds. The fix does not depend on this, but the PR text must not carry the fps explanation, and proof (c)'s expectation that the old reading drifts at 15 fps has no basis. I took this from the engine source as I know it, not from a run.
- Claimed: 'machine_fx_test ... runs at an unlocked frame rate.' Only true in the sense that no `--fixed-fps` is passed. The headless frame delay above still applies.
- Proof (b), moving `cam` back 1 m before the reading, says nothing about the redraw form, because any form that refits after a move reads 0.900. It does not model the real cause either: the arm moving the camera inside a physics tick that falls after the frame's fit. A plant that moves the camera inside a node's _physics_process does model it (see better_plan).
- Proof plant for LEAD-176: `if _index == 13 and _ticks == 5: OS.delay_msec(80)` may never fire. If ticks 5 and 6 land in the same engine iteration (common at about 145 fps against 90 Hz), _process never sees `_ticks == 5`, the unchanged test stays green and the plant proves nothing. A condition of `_ticks >= 3`, or a plant-free `--fixed-fps` run, is reliable.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** Part 1 (machine_fx_test). Add one line, `await physics_frame`, right after the settle loop (after line 152, before `var widths := {}`). Do not add `fx._draw_word(slot)` and do not use create_timer.

Why it works:
- After the settle loop exits at frame K's process_frame, the await lets frame K's _process run: first the camera (game.gd:209), then MachineFx (child of presentation, game.gd:304; no process_priority anywhere). MachineFx re-fits every word.
- The coroutine then resumes at the next physics_frame. SceneTree emits that signal before any node's physics processing, including SpringArm3D's internal physics step, which is the only thing that moves the camera between frames (chase_camera.gd:112-114; spring_length is written only in _process at line 387).
- So the reading always pairs each label's fitted scale with the camera that fit used, for any number of ticks per frame. It reads 0.900 on every machine.
- It reads the game's real state, so it still goes red if the per-frame redraw or the slam settle is lost, if the fit stops clamping, or if the room's share changes.
- It reaches no new private member, needs no comment, and passes L1. `await physics_frame` is the common idiom: 2168 lines in tests/, two of them already in this file at lines 46 and 52.

Side effects the writer must check:
- The rest of the test (boss phase, both falls, pools) now resumes inside a physics frame until its next `await process_frame`.
- MachineFx's `_clock` is one frame further on.
- `_queue` is consumed only in MachineFx._process, so the checks of `_queue.size()` (FALL_BLASTS + 1 and + 2) are unaffected.
- boss_phase's word is forced (machine_fx.gd:718), so WORD_GAP does not apply to it.
- Confirm every check in the file stays green.

Part 2 (char_movement_test, LEAD-176). Keep the scope's 2-line guard at the top of `_physics_process`:

	if _between_frames.is_valid():
		return false

It is the least code, and the analysis holds:
- `_between_frames` is set only at line 327.
- `Dictionary.get` does not insert, so `_shove_end` writes into a throwaway dict.
- `shove_now` sets velocity directly (player_ball.gd:577).
- The warm batch shim forwards both callbacks (test_batch_shim.gd:15-22).

Mac proofs:
- (1) Plant for part 1, never committed. Add a temporary inner class `class Drift extends Node` whose `_physics_process` runs `cam.position.z += 1.0`. Add one to root just before the settle loop and free it after the reading. Run with `--fixed-fps 90`, which gives exactly one tick per frame. ChaseCamera._process rewrites `cam.position` every frame, so the drift stands in for the arm's move inside a tick. Expect: unchanged test red at about 0.80; fixed test green at 0.900.
- (2) Plant that proves part 1 kept its strength. Temporarily change machine_fx.gd:806 to `if slot["t"] < WORD_SLAM: _draw_word(slot)`. Expect: both the fixed test and the unchanged test red on both word checks. A redraw-form test would stay green, which is the reason the redraw form was rejected. Revert.
- (3) Part 2 without any edit. Run the unchanged test with `--fixed-fps 15` (6 ticks a frame), then with `--fixed-fps 10` if 15 stays green. Expect `[shove through hit-stop] ... nan ... -> FAIL`, and the fixed test green with the numbers an unplanted run prints. If neither rate reddens the unchanged test, use the delay plant with `_index == 13 and _ticks >= 3`.
- (4) Linux. CI was red on 3 of 3 runs of PR 1410 and 1 of 2 of PR 1409 (KNOWN-FAILING.tsv:24), so CI reproduces the fault. Ask for at least two green CI runs of the Godot job, or one run on the Linux PC, which can run checks under AGENTS.md.

Searches I ran, all at 3080ace8a:
- `git grep -n -F 'create_timer' -- sketches/core-loop/tests`: 0 lines.
- sketch-lint.baseline.json L1: 15 keys, neither test.
- `git grep -n -P 'WORD_SLAM|WORD_FIT|_draw_word|held to the view|keeps its size'`: machine_fx_test.gd is the only test hit.
- `git grep -n -P '_draw_word\(' -- machine_fx.gd`: 318, 352 (the definition) and 806.
- `git grep -n -P 'process_priority|process_physics_priority|move_child|process_mode'` over game.gd, presentation.gd, machine_fx.gd and chase_camera.gd: only presentation.gd:388/391 (hide_ui, which this test never calls).
- Writers of the camera transform across src, other than ChaseCamera._process: only `snap()`, called at stage entry and by bosses.
- `create_tween`, `call_deferred` and `set_deferred` in chase_camera.gd, juice.gd and machine_fx.gd: one hit, juice.gd:455 `flush.call_deferred()`, which does not touch the camera.
- Unmerged sweep branches touching the T8 files: B6, briefs and G2 have 0. The L3 branch touches machine_fx.gd and test_batch_driver.gd, but L3 is landed and T8 changes neither file. E3 and T7 are merged.

What I could not settle:
- Which camera motion Linux sees.
- The real headless frame rate on each machine. One temporary print of the change in Engine.get_physics_frames() across the last settle frame would settle it.

**What the brief must carry.**
- Part 1 is one line, `await physics_frame`, after the settle loop in tests/machine_fx_test.gd. Do not use the private redraw `fx._draw_word(slot)`: it makes both word checks blind to MachineFx._process redrawing words and settling the slam, and this test is the only pin on that. Do not use `create_timer`: lint L1 (scripts/sketch-lint.mjs:70-83, run over every tests/*.gd) rejects it, and the baseline has no entry for this file.
- Part 2 is the 2-line `_between_frames` guard at the top of `_physics_process` in tests/char_movement_test.gd. No other change, no comment, and no change to any threshold or label.
- List the checks after the reading that now resume inside a physics frame (boss phase, Brindle's and the waking fall's queue sizes, the wink, the pools). Confirm all of them still pass; the reason they do goes in the PR text, not in a comment.
- Mac proof for part 1 uses a plant that models the cause: a temporary Node whose `_physics_process` adds 1.0 to `cam.position.z`, added to root before the settle loop and run with `--fixed-fps 90`. Expect the old test red at about 0.80 and the new one green at 0.900. A second, temporary edit of src, `_draw_word` only while t < WORD_SLAM at machine_fx.gd:806, must turn the new test red. Revert both edits and show that `git diff --stat` lists only the two test files, with 1 and 2 added lines.
- Mac proof for part 2: first an unedited run of the unchanged test with `--fixed-fps 15` (or 10). Fall back to a delay plant guarded by `_index == 13 and _ticks >= 3`, not `_ticks == 5`. Report the NAN line before the fix and the unplanted numbers after.
- Put every direct Godot run in a small script file under artifacts/local/ that uses the literal absolute path of the Godot binary and a literal HOME scratch folder, and run it by name. The inline form `HOME="$PWD/..." "$GODOT_BIN" ...` after the export line sets and uses a variable in one command, which the writer's command rule forbids; it can stall on a permission prompt.
- Run `npm run sketch:lint` and the plain `npm run sketch:fast -- --base origin/entropy/gate` only after every plant is reverted. L1 flags `OS.delay_msec` and `create_timer` in tests.
- Do not explain the Mac's 0.900 by 'hundreds of frames a second'. Headless Godot sleeps about 6.9 ms a frame, so it likely runs near 145 fps on both machines. If the PR text gives a reason, measure ticks per frame at the reading with a temporary print.
- Linux evidence: CI was red on 3 of 3 runs of PR 1410 and 1 of 2 of PR 1409. Ask for at least two green runs of the CI Godot job on machine_fx_test, or one run on the Linux PC. Otherwise say plainly that Linux was not shown.
- Leave project-guide/handoff/KNOWN-FAILING.tsv alone. A passing listed-red test only logs (scripts/known-failing.mjs:313-341), and the coordinator owns the row. LEAD-176 lands only its shove item, so the coordinator splits the row or keeps it open. No pool row exists for the machine_fx flake. rivet.md:352's line citation becomes a doc lead.
