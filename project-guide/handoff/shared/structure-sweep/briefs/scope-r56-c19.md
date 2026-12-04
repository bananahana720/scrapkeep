# Scope of unit C19, round 56

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C19: a public name for the game's _screen_key (LEAD-341)

**Why.** The owner is Game in sketches/core-loop/src/game.gd. `func _screen_key(key: int) -> bool` is at line 1213 and is the screen key router. It swallows every key while launch_take.busy(), then branches on flow.state_name(): title (jukebox, radio and walk pages, Space/Enter start, C continue, H/A/S/K pages, dev B breath), class_select (1..9 pick a pilot), dead (N, C, T) and summary (latch, K/Esc camp, Space/Enter, N). It answers whether the key was used. In src/ it has two internal callers, both in game._input (lines 1156 and 1161), and one cross-object reach from Screens.press_key (src/ui/screens.gd:1349). Tests cannot reach it through _input, because _input returns at once in test_mode. So 36 test files, 2 tools and 1 formal replay script call `game._screen_key(KEY_X)` directly. No public method does the same job. pad_screen_key(event) maps a pad press to a key code and routes nothing. Screens.press_key(String) takes a keycap label and remaps C to Space on the summary screen, so it cannot replace an int key call. No call("_screen_key"), has_method, Callable or other string reach exists anywhere. So dropping the underscore is a pure rename with no change at runtime. The game.gd function becomes `func screen_key(key: int) -> bool` and every caller moves in the same commit. This joins the existing pad_screen_key family, adds no layer and deletes the private name. No guard pins this private reach, so no guard needs lowering. There is one hidden pin that the lead did not name: scripts/gate/model-receipts.test.mjs ("every underscore-led name a model's spec or coverage page cites lives in one of its covered files"). It reads `_screen_key` from .agents/skills/scrapkeep-verify-formal/models/RunFlow.tla and references/coverage.md. I checked it on a scratch copy. Renaming only the code fails it with `actual: [ 'run-always-ends _screen_key' ]`. Renaming coverage.md and RunFlow.tla too makes it pass (pass 1, fail 0). So those two files must move in the same commit. The lead's count (201 lines in 42 files) also counted pad_screen_key. The exact count is 182 lines in 48 files repo-wide, of which 165 are call sites: 157 in tests, 4 in src (the definition plus 3 calls), 2 in tools and 1 in the replay script.

**Files it would change.**
- sketches/core-loop/src/game.gd
- sketches/core-loop/src/ui/screens.gd
- sketches/core-loop/tools/clip_dump.gd
- sketches/core-loop/tools/look_harness.gd
- sketches/core-loop/CONTRACTS.md
- .agents/skills/scrapkeep-verify-formal/replay/new_run_under_swipe.gd
- .agents/skills/scrapkeep-verify-formal/references/coverage.md
- .agents/skills/scrapkeep-verify-formal/references/lessons.md
- .agents/skills/scrapkeep-verify-formal/models/RunFlow.tla
- sketches/core-loop/tests/alpha_flow_run_test.gd
- sketches/core-loop/tests/arena_stands_camp_test.gd
- sketches/core-loop/tests/camp_hub_test.gd
- sketches/core-loop/tests/camp_interact_rebind_test.gd
- sketches/core-loop/tests/camp_living_test.gd
- sketches/core-loop/tests/camp_menu_generic_sounds_test.gd
- sketches/core-loop/tests/camp_station_keys_test.gd
- sketches/core-loop/tests/camp_stations_smoke_test.gd
- sketches/core-loop/tests/death_menu_timing_test.gd
- sketches/core-loop/tests/death_summary_loop_test.gd
- sketches/core-loop/tests/ending_sequence_test.gd
- sketches/core-loop/tests/experimental_live_game_test.gd
- sketches/core-loop/tests/input_pad_menus_test.gd
- sketches/core-loop/tests/input_pad_test.gd
- sketches/core-loop/tests/jukebox_tunes_test.gd
- sketches/core-loop/tests/launch_take_test.gd
- sketches/core-loop/tests/pilot_live_craft_and_motion_test.gd
- sketches/core-loop/tests/profile_unlock_gate_test.gd
- sketches/core-loop/tests/profile_unlock_sequence_test.gd
- sketches/core-loop/tests/radio_page_test.gd
- sketches/core-loop/tests/roster_test.gd
- sketches/core-loop/tests/run_opening_test.gd
- sketches/core-loop/tests/spine_arena_retry_test.gd
- sketches/core-loop/tests/ui_achievements_page_test.gd
- sketches/core-loop/tests/ui_breath_row_test.gd
- sketches/core-loop/tests/ui_camp_menu_test.gd
- sketches/core-loop/tests/ui_continue_test.gd
- sketches/core-loop/tests/ui_customize_page_test.gd
- sketches/core-loop/tests/ui_ending_screen_test.gd
- sketches/core-loop/tests/ui_menu_click_test.gd
- sketches/core-loop/tests/ui_pause_menu_test.gd
- sketches/core-loop/tests/ui_settings_pad_rebind_test.gd
- sketches/core-loop/tests/ui_settings_paged_test.gd
- sketches/core-loop/tests/ui_settings_pages_test.gd
- sketches/core-loop/tests/unlock_live_brindle_test.gd
- sketches/core-loop/tests/w50_ui_stage_d_test.gd

**Searches it ran.**
- git grep -n -P '_screen_key' TIP -- sketches/core-loop/src sketches/core-loop/tools: game.gd 1072 (pad_screen_key), 1155-1156, 1161, 1213 (the definition); screens.gd 1349; tools/clip_dump.gd 67; tools/look_harness.gd 1284
- git grep -c -P '_screen_key' TIP -- sketches/core-loop: 42 files, 201 lines. This is the lead's number, and it includes pad_screen_key
- git grep -c -P '(?<![A-Za-z0-9])_screen_key\b' TIP -- . (exact name): 48 files, 182 lines. tests/ has 36 files and 161 lines, src/ 2 files and 4 lines, tools/ 2 files and 2 lines, .agents/ 4 files and 6 lines, project-guide/ 2 files and 4 lines, and the sketch's DESIGN-NOTES.md plus CONTRACTS.md 2 files and 5 lines
- git grep -h -P '(?<![A-Za-z0-9])_screen_key\(' with comment lines dropped: tests 157, tools 2, src 4 (the definition plus 3 calls), replay 1
- git grep -n -P '["\x27]_screen_key' TIP -- .: 0 (no string reach)
- git grep -n -P '(call|has_method|callv|Callable)\([^)]*_screen_key' TIP -- .: 0
- git grep -n -P '(?<![_A-Za-z])screen_key\b' TIP -- .: 0 (the new name is free; no subclass or double defines it)
- git grep -n -P 'func\s+_?screen_key|super\._screen_key' TIP -- .: 1 (game.gd:1213 only; none of the `class X extends "res://src/game.gd"` tests override it)
- git grep -n -P '(?<![A-Za-z0-9])_screen_key\b(?!\()' over src/tests/tools/replay: 4 comment lines that name it (camp_menu_generic_sounds_test:225, input_pad_menus_test:12, ui_ending_screen_test:11, ui_pause_menu_test:13). The codemod renames them in place and adds no comment
- receiver shapes of `._screen_key`: `_game` 147, `game` 15. Every one is a direct method call, and no line has two hits
- git grep -n -F 'game\\._' TIP -- tests tools scripts: 0. No lint rule in scripts/sketch-lint.mjs (L1 to L24, W*, S8) pins private calls. tests/unit/world_reach_ins_case.gd STRING_REACH covers string reaches in src/ only, and test_tool_owners_test.gd checks key-push helpers and screens._body, not _screen_key. So there is no guard to lower
- git grep -n -P 'citedNames|coveredFiles|syncCommit' TIP -- scripts: scripts/gate/model-receipts.test.mjs:239-255 pins every underscore-led name in RunFlow.tla and coverage.md (live part, before '## Sync history' at line 53) to a covered file. I ran it on a scratch archive: it fails after a code-only rename and passes once coverage.md and RunFlow.tla are renamed too
- git show TIP:scripts/sketch-fast.mjs NODE_PATH_RULES: no rule maps .agents/ or game.gd to model-receipts.test.mjs. The plain sketch:fast call will not run that Node test, so the writer must run it by hand
- scripts/ci/dated-records.json: sketches/core-loop/DESIGN-NOTES.md is listed under 'log' and project-guide/handoff/shared/structure-sweep/tools-tests.md under 'frozen', so neither may be edited
- pool.tsv open rows for D11, T24, T25, C20 (LEAD-320: boss_model.gd and mind_hand.gd) and C21 name no file that C19 changes, and K9's files (combat/*.gd, presentation/audio.gd, tests/unit/combat_helper_owners_case.gd) are disjoint from them

**Parts.**
- **Rename on the owner.** In sketches/core-loop/src/game.gd, change `func _screen_key(key: int) -> bool:` (line 1213) to `func screen_key(key: int) -> bool:`. Change its two internal calls in `_input` (line 1156 `pad_key != KEY_NONE and _screen_key(pad_key)` and line 1161 `if _screen_key(event.physical_keycode):`) to `screen_key(...)`. Nothing else in game.gd changes. The private name is gone, with no wrapper or alias left behind.
- **Move the src and tools callers.** In src/ui/screens.gd:1349 (Screens.press_key), change `game._screen_key(...)` to `game.screen_key(...)`. In tools/clip_dump.gd:67 and tools/look_harness.gd:1284, change `game._screen_key(KEY_K)` to `game.screen_key(KEY_K)`.
- **Move the 36 test files.** Change every `_game._screen_key(` and `game._screen_key(` to the public name (157 call lines), and rename the 4 existing comment mentions in place. No expected value changes. Do it with a codemod in the same commit: a short Node script under artifacts/local/, pasted into the PR text. The script runs `git grep -l -P '(?<![A-Za-z0-9])_screen_key\b' -- sketches/core-loop/src sketches/core-loop/tests sketches/core-loop/tools sketches/core-loop/CONTRACTS.md .agents/skills/scrapkeep-verify-formal` through execFileSync, then reads each file and writes it back with `.replace(/(?<![A-Za-z0-9])_screen_key\b/g, 'screen_key')`. Expect 45 files: 36 tests, 2 src, 2 tools, CONTRACTS.md and 4 under .agents. The lookbehind leaves pad_screen_key untouched.
- **Formal skill files (mandatory, same commit).** .agents/skills/scrapkeep-verify-formal/replay/new_run_under_swipe.gd:40 `_game._screen_key(KEY_1)` becomes `_game.screen_key(KEY_1)`. references/coverage.md lines 7, 10 and 36 (all in the live part, above '## Sync history') and models/RunFlow.tla:26 (an existing comment) take the new name. Without these, scripts/gate/model-receipts.test.mjs fails with `run-always-ends _screen_key`. Also rename references/lessons.md:11, which names the function as it stands now. Do not append a sync-history line to coverage.md: that line claims a TLC rerun, which is the Gate's job, and the rename changes no modelled transition.
- **Live docs.** In sketches/core-loop/CONTRACTS.md:739, change '`_screen_key` maps H on the title' to '`screen_key`'. Leave DESIGN-NOTES.md (4 lines, a dated log), structure-sweep/tools-tests.md (frozen) and pool.tsv (the Gate's record) alone.
- **Guard.** Add none and lower none. No guard pins this reach. Deleting the private name is the guard: a reintroduced `_game._screen_key(...)` raises 'Nonexistent function' at runtime in the test that makes the call. After the change, `git grep -n -P '(?<![A-Za-z0-9])_screen_key\b'` must print only DESIGN-NOTES.md (4), tools-tests.md (1) and pool.tsv (3).

**Left, with reasons.**
- Screens.press_key(String) stays as it is. It is the button path (a keycap label plus the summary remap from C to Space), not a duplicate of the int entry, and folding it in would change its callers' signature.
- pad_screen_key keeps its name. It is already public and only maps a key.
- game._input keeps returning early in test_mode. Routing tests through Input.parse_input_event instead would rewrite 157 calls and change what the tests exercise.
- DESIGN-NOTES.md (dated log), tools-tests.md (frozen) and pool.tsv (the Gate's record) keep the old name in historical text.
- The coverage.md Sync history keeps its last line. The receipt will report that game.gd changed since the sync commit, as it already does for other game.gd changes, and the Gate's next formal sync owns that line.
- _dev_key and _input stay private. Their callers are not in this lead, and CORE-19's input half is a separate unit.

**Done looks like.** The single commit renames Game._screen_key to Game.screen_key in game.gd and moves all 165 call sites in the same commit: game.gd (2 calls), screens.gd, 2 tools, 36 tests and the formal replay script. CONTRACTS.md, coverage.md, RunFlow.tla and lessons.md take the new name. `git grep -n -P '(?<![A-Za-z0-9])_screen_key\b'` leaves only the 8 record lines in DESIGN-NOTES.md, tools-tests.md and pool.tsv. No expected value and no behaviour changes. The PR text carries the codemod script and the before and after grep counts. The plain `npm run sketch:fast -- --base origin/entropy/gate` call is green, with an extra `--test` call for any changed test it deferred. `node --test scripts/gate/model-receipts.test.mjs`, `npm run sketch:lint`, `npm run check:docs`, `npm run check:project` and `npm run check:skills` are green.

**Focused tests.**
- npm run sketch:fast -- --base origin/entropy/gate (one plain call; it picks the 36 changed tests directly, plus the game.gd, screens.gd and tool referrers)
- an extra npm run sketch:fast -- --base origin/entropy/gate --test <name> for any changed test the plain call deferred as a bot or over budget (likely candidates: alpha_flow_run_test, spine_arena_retry_test, experimental_live_game_test, w50_ui_stage_d_test)
- node --test scripts/gate/model-receipts.test.mjs (sketch:fast's NODE_PATH_RULES do not reach it; it pins the names coverage.md and RunFlow.tla cite)
- npm run sketch:lint
- npm run check:docs and npm run check:project (CONTRACTS.md, coverage.md and lessons.md change)
- npm run check:skills (a file under .agents/skills changes; the pre-push hook also runs it)
- optional proof: run the replay `$GODOT_BIN --headless --path sketches/core-loop --script ../../.agents/skills/scrapkeep-verify-formal/replay/new_run_under_swipe.gd`, with an isolated HOME, on the base and on the head, and check that the output lines are identical

**Risks.**
- The hidden pin scripts/gate/model-receipts.test.mjs is not picked by sketch:fast. A writer who renames only code ships a red Node test that npm test and the gate catch later. The brief must name it.
- A codemod that matches `_screen_key` without the lookbehind would turn pad_screen_key (42 lines in 10 files) into padscreen_key. Use `(?<![A-Za-z0-9])_screen_key\b`.
- Some of the 36 changed tests may be slow or bot tests that the plain sketch:fast call defers. Each deferred one needs an extra --test call, or a missed caller could hide there. A missed caller still fails loudly at runtime, but only when that test runs.
- Writer rules forbid pipes and `$(...)` in commands, so the codemod should be a Node script file under artifacts/local/ that uses execFileSync for git grep, run by name.
- game.gd is a sketch:fast hub, so the call will take a while (one call, waited on in the foreground).

**Not settled.**
- I did not run Godot. Whether any of the 36 tests is a bot test that sketch:fast defers depends on the timing data on the machine. The writer sees it in the plan output.
- Whether the Gate wants the formal coverage page's Sync history extended for this rename. I recommend no: the rename changes no modelled transition, and the receipt's drift note on game.gd is routine.
- Overlap and order: no file overlap with K9 (in flight), D11, T24, T25, C20 or C21, so C19 can land in any order. Base it on the tip after K9 lands. K9 does not touch any C19 file.
- Fit: one writer, one session, one mechanical commit. The cost is dominated by the sketch:fast wait, not the edit.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- None that break the plan. Every count I re-ran matches the scope. Exact-name grep `(?<![A-Za-z0-9])_screen_key\b` over the whole repo: 48 files, 182 lines. Test call lines with comments dropped: 157, in 36 test files. Receivers of `._screen_key(`: `_game` 147, `game` 15. src and tools lines: game.gd 1156, 1161 and 1213, screens.gd 1349, clip_dump.gd 67, look_harness.gd 1284. The .agents hits are 4 files and 6 lines (RunFlow.tla 1, coverage.md 3, lessons.md 1, replay 1). The coverage.md Sync history line at 65 matches only `pad_screen_key`, so the codemod's lookbehind leaves it alone, which is right.
- One small imprecision: the scope cites model-receipts.test.mjs:239-255. The live name check is the test at line 245, and `unhomedNames` is at about 237. Its finding is still correct: the test reads RunFlow.tla and the live part of coverage.md, matches `(?<!\w)name(?!\w)` against the covered files, and skips Sync history.

**Overlap with the unit in flight.**
- K9 (PR 1489, head adc0322d4): `git diff --stat TIP...adc0322d4` lists only combat/chaser.gd, dunk.gd, line_cutter.gd, prop_crew.gd, ultimate.gd, presentation/audio.gd and tests/unit/combat_helper_owners_case.gd. None of these is a C19 file, so C19 needs no line in them.
- No file overlap with D11, T24 (tests/unit/bmb_seams_case.gd), T25, C20 (boss_model.gd and mind_hand.gd) or C21 (src/combat and src/presentation, whose guards are world_reach_ins_case.gd and sound_boundaries_case.gd). C19 changes none of those files. Any order works. Base C19 on the tip after K9 lands.

**The plan the check recommends.** No plan leaves less code. A pure rename to `screen_key` deletes the private name, adds no layer and joins the public `pad_screen_key`. Keep the scope's plan as it stands. Renaming lessons.md:11 is optional, because that line is lesson evidence and no test reads it. Renaming it is fine since the file is not in dated-records.json, but leaving it alone would also be defensible. If the writer leaves it, the final grep must list it as a ninth remaining line.

**What the brief must carry.**
- Name the hidden pin. Run `node --test scripts/gate/model-receipts.test.mjs` by hand. Neither sketch:fast nor the pre-push hook reaches it: `git grep -n -P 'model-receipts|verify-formal|\.agents'` over scripts/sketch-fast.mjs, scripts/hooks/pre-push, scripts/ci/node-tests.mjs and package.json printed 0 lines. The test fails unless RunFlow.tla:26 and coverage.md lines 7, 10 and 36 are renamed in the same commit.
- No other pins to lower. I checked: dev_boundaries_owners_test.gd scans `X._y(` in src/dev only, and src/dev has no _screen_key. test_tool_owners_test.gd has no screen_key token. world_reach_ins_case.gd and sound_boundaries_case.gd pin other names. scripts/deep-sweep.mjs D2 is a report under `npm run sweep:deep`, not a gate. check-docs, check-project and check-skills have no code-name check. No test lists game.gd's methods with get_script_method_list. No .tscn, .tres, uid or string reach names it (call, has_method, Callable and get: 0).
- The codemod must scope its file list by path: sketches/core-loop/src, tests and tools, sketches/core-loop/CONTRACTS.md and .agents/skills/scrapkeep-verify-formal. Expect 45 files. The list must never include DESIGN-NOTES.md or tools-tests.md (both in scripts/ci/dated-records.json) or pool.tsv. Use the lookbehind `(?<![A-Za-z0-9])_screen_key\b`, or pad_screen_key (42 lines) gets mangled.
- Acceptance grep after the change: `git grep -c -P '(?<![A-Za-z0-9])_screen_key\b'` prints only DESIGN-NOTES.md 4, tools-tests.md 1 and pool.tsv 3. That is 9 if the writer leaves lessons.md:11. Also `git grep -n -P 'func\s+screen_key'` prints game.gd only.
- Do not append a Sync history line to coverage.md. game.gd and screens.gd already have 67 commits since the run-flow sync commit abd1e4b09, so the receipt's drift is routine and the Gate owns that line.
- game.gd is a sketch:fast hub. Make one plain call, then a single extra `--test a,b,...` call that carries `--base-check` for every changed test the plan deferred. Do not plant anything.
