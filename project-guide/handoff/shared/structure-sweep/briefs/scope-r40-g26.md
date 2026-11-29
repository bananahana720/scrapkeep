# Scope of unit G26, round 40

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G26: second comment slice of LEAD-170, over sketches/core-loop/tools (base 57138f3fb)

**Why.** At 57138f3fb the judge classes 282 comment spans under tools/ as `other`: 272 whole-line GDScript comments in 16 .gd files plus 10 in one .gdshaderinc. There are no inline or trailing spans, no machine spans, no quirk spans and no refusals. I got this by porting scanGd/scanShader/classify to Python and running it over a `git archive` copy of tools/. I did not run node. Cross-check: `git grep -c -P '^\s*#' 57138f3fb -- 'sketches/core-loop/tools/*.gd'` sums to 272 in 16 files, and the count is the same at 50e0c0020. So LEAD-170's "215 in tools" is wrong; the real figure is 282. Two files hold 230 of the 272 lines: park_bake.gd (41) and park_graph.gd (189). Both are covered by committed tool hashes in 14 generated json files, so the slice is mostly one hash re-pin chain, and that chain is mechanical. tools/bot_driver.gd holds no comment, so the slice touches nothing B8 owns. G23 changed no tools file and none of the three src files the park hashes cover, so there is no file overlap with G23. The slice removes about 270 lines and adds no layer. 17 files hold `other` comments (16 .gd plus the include): ace_bounce.gd 1, clip_dump.gd 1, grade_probe.gd 1, interp_audit.gd 1, offscreen_probe.gd 3, offscreen_window.gd 2, park_bake.gd 41, park_graph.gd 189, perf_bench.gd 1, qa/collision_sweep.gd 2, qa/invisible_walls.gd 1, qa/snag_probe.gd 1, qa/snag_sweep.gd 1, test_batch_driver.gd 2, vertex_colour_probe.gd 1, water_flow_stills.gd 24, blender/dig_stone/target_bed4.gdshaderinc 10. budget_audit.mjs holds only its `#!` line, which is machine. Many of the single lines are broken sentence fragments, for example "...and the headless" in clip_dump.gd:3 and "(PLAYER-FX.md, ..." in grade_probe.gd:2. An earlier pass, 3b36414a0 ("Phase 2 /no-comments for Slice 6"), kept every line that named an outside word and dropped its neighbours. `git show 3b36414a0^:<file>` shows the full original sentences.

**Files it would change.**
- sketches/core-loop/tools/interp_audit.gd
- sketches/core-loop/tools/offscreen_window.gd
- sketches/core-loop/tools/perf_bench.gd
- sketches/core-loop/tools/qa/collision_sweep.gd
- sketches/core-loop/tools/qa/snag_probe.gd
- sketches/core-loop/tools/test_batch_driver.gd
- sketches/core-loop/tools/ace_bounce.gd
- sketches/core-loop/tools/clip_dump.gd
- sketches/core-loop/tools/grade_probe.gd
- sketches/core-loop/tools/offscreen_probe.gd
- sketches/core-loop/tools/park_bake.gd
- sketches/core-loop/tools/park_graph.gd
- sketches/core-loop/tools/qa/invisible_walls.gd
- sketches/core-loop/tools/qa/snag_sweep.gd
- sketches/core-loop/tools/vertex_colour_probe.gd
- sketches/core-loop/tools/water_flow_stills.gd
- scripts/gate/display-run.mjs (only the four hash strings in watchedTools)
- sketches/core-loop/assets/park/{park_crown,park_dam,park_flume,park_islands,park_pit,park_sinkhole,park_test}/bake.json (tool_sha256 line only, regenerated)
- sketches/core-loop/assets/park/{same seven}/graph.json (bake_sha256 and tool_sha256 lines only, regenerated)

**Searches it ran.**
- Counts are from a Python port of comment-lines.mjs (scanGd, scanShader, classify, MACHINE_PREFIXES, QUIRK_TAG) run over `git -C <probe> archive 57138f3fb sketches/core-loop/tools`: 282 `other` spans in 17 of 134 .gd/.gdshaderinc files, all whole-line, 0 machine, 0 quirk, 0 refused. budget_audit.mjs (the 135th judged file) holds only `#!`, which is machine.
- `git grep -c -P '^\s*#' 57138f3fb -- 'sketches/core-loop/tools/*.gd'` gives 272 lines in 16 files, the same at 50e0c0020. `git grep -c -P '^\s*(#|//)' 50e0c0020 -- 'sketches/core-loop/tools/*.gdshaderinc' 'sketches/core-loop/tools/*.mjs'` gives target_bed4.gdshaderinc 10 and budget_audit.mjs 1 (the shebang).
- `git grep -n -P '#' ... | grep -v -P ':\s*#'` over tools .gd: 34 lines with a # after code. The port finds every one inside a string; none is a trailing comment.
- Emulating `--candidates` (OUTSIDE_WORDS regexes) over the 272 doomed .gd lines: 18 candidates in 15 files. It misses qa/snag_sweep.gd:3, because the lookbehind (?<![\w-]) skips `--headless`.
- Machine headers, `git grep -n -P '<pat>' 57138f3fb -- sketches/core-loop/tools` for '^@tool', '#\s*smoke:', '#\s*lint:', '# fast-lane sources:', '# --- ', 'quirk:': 0 @tool, 0 lint, 0 fast-lane, 0 quirk. The only smoke hit is coordinator/lane-ledger.tsv:28, a .tsv the judge does not read. The only '# --- ' hits are park_graph.gd:363, 1064 and 1696, section rules without `P-C` or `end `, so `other`. Result: no machine-read header under tools/ apart from budget_audit.mjs's `#!`.
- `git grep -l -P '0890b118b5bbfb11|00314c58fad4be26' 57138f3fb` gives 14 files: the seven assets/park/*/bake.json (tool_sha256) and seven graph.json (tool_sha256). `cat park_bake.gd park_stamps.gd | shasum -a 256` = 0890b118... confirms bake tool_sha256 = sha256(tools/park_bake.gd ++ src/world/park/park_stamps.gd). graph tool_sha256 = sources_sha256([tools/park_graph.gd, src/world/park/park_graph.gd, src/world/park/park_placement.gd], var_to_str of five WardenSwarm constants).
- Grepping the seven bake.json sha256 values hits only the seven graph.json bake_sha256 lines (graph.json bake_sha256 = sha256 of bake.json). Grepping the graph.json sha256 for park_dam and park_test gives 0 hits.
- `git grep -n -P '3a606ba0778a|c9da9cb92150|e033ff58cb10|e05fe9d30f1c' 57138f3fb` gives scripts/gate/display-run.mjs:169,171,178,180,182 (watchedTools) and artifacts/proof/w44-water-flows/capture.json:7, a dated record with no reader (`git grep -F w44-water-flows -- scripts tests` gives 0). shasum of the live files matches all four pins.
- Tests naming tools paths outside load lines, `git grep -n -P '"res://tools[/"]' 57138f3fb -- sketches/core-loop/tests | grep -v load`: about 75 hits. Direct text reads of G26 files: dev_boundaries_owners_test.gd:81 (test_batch_driver.gd, checks only `not contains("live_run_bridge.gd")`) and park_graph_test.gd:300 (SourceScan.text(TOOL) for WardenSwarm\.X; no doomed comment names WardenSwarm). The other text reads are bot_driver.gd (B8, no comments) and stress_capture.gd (no comments).
- Folder scans over res://tools: every_script_compiles, test_tool_owners, bmb_seams_case, comfort_owner_case, mesh_fx_owners_case, mesh_primitive_owners_case, sound_boundaries_case, ui_leaves_case, world_reach_ins_case. Grepping the 272 doomed lines for every token those patterns key on (reduced_motion, InputEventKey, AudioServer, bevel|torus|append_box, Parts\., Synergies, threaded_in, \._[a-z], audio\., engine\., func/const/var, preload(, res://): 0 pattern hits. The only near hits are two `res://tools/park_*.gd` usage lines that no scan reads.
- scripts/ readers: `git grep -n -P 'readFileSync\([^)]*tools[^)]*\.gd' 57138f3fb -- scripts` gives only sketch-lint.test.mjs:1086 and 1435 (parseBatchDriver of test_batch_driver.gd, which reads refs and _reset() code, not comments). sketch-lint.mjs L13_ALLOWED counts DisplayServer.get_name() through codeLines, which skips comments. perf_bench.gd:1135 writes its own sha256 into its output as provenance only; nothing compares it.
- Line pins: `git grep -n -P 'tools/(park_bake|...|qa/snag_sweep)\.gd:\d+' 57138f3fb -- . ':!*.md'` gives one hit, a comment in tests/park_bake_spike_test.gd:17, not a pin. Markdown hits are only survey files, perf-lab/ledger.md (records) and design-v3/park/stages/2-park_flume.md:436 and 6-park_crown.md:60, which are already stale.
- Self-printing: `git grep -n -P 'source_code|get_script\(\)\.resource_path' -- tools` shows only test_batch_driver.gd:161 (sets a test's source) and traversal_line.gd (B8's). No G26 tool reads its own text or prints a usage block taken from its comments; park_bake/park_graph print a literal 'pass --map=<map_id>'.
- target_bed4.gdshaderinc: tools/blender/dig_stone/stone_material.py:10 reads it and embeds it verbatim into assets/materials/dig_stone/stone.tres (`git grep -c -F 'Unit LKP2: the sandstone beds' -- assets` gives 1). README.md:45 and manifest.json say it is vendored verbatim from 515f919, and `git show 515f919:.../target_bed4.gdshaderinc` matches.
- Overlap: `git diff --name-only 57138f3fb...6d0123ea4 -- sketches/core-loop/tools scripts` gives 0 files. `git grep -c '#' 57138f3fb|6d0123ea4 -- src/world/park/{park_stamps,park_graph,park_placement}.gd` gives 0 at both commits, so G23 moves neither park hash. display-run.mjs imports acquireSlot from scripts/lib/machine-lock.mjs (G24's file).
- Picking: scripts/sketch-fast.mjs PATH_RULES 'park data' (/(^|\/)parks?\/|(^|\/)park_[^/]*$/) picks the park tests for tools/park_*.gd and assets/park/*. The asset rule picks asset_registry/dress_mds/dress_mdm for the bake.json changes. SCANNED_SCRIPT picks every folder-scanning test.

**Parts.**
- **Part 1: tag the true quirks (no strip yet) and re-pin offscreen_window.gd's watched hash.** The brief lifts the comment rule for exactly these edits, nine lines in six files:
- tools/interp_audit.gd:62: prefix `quirk: ` ("Headless never draws, so frame_pre_draw never fires: a node that processes last stands in."). It explains the Late node with process_priority 2147483647.
- tools/offscreen_window.gd:3 and :4: prefix both. They are two sentences, so each takes its own tag. This is the macOS/Cocoa startup-window quirk behind apply()'s env check.
- tools/perf_bench.gd:187: prefix it, and change the closing "," to ".". This is Godot's low_processor_usage_mode_sleep_usec default (6900 us) when headless, which the next code line zeroes.
- tools/qa/collision_sweep.gd:445: drop the leading fragment "reads them), else per instance. ", then prefix. Line 446 continues it under the judge's rule because 445 ends without punctuation. This is the headless dummy renderer with no MultiMesh instance data, behind _instances()'s instance_buffer fallback and the AppShell.headless() checks.
- tools/qa/snag_probe.gd:76: drop the leading "mesh covers it. ", change the trailing ", so" to ".", then prefix. It explains `multimesh_trusted = not AppShell.headless()` at line 79.
- tools/test_batch_driver.gd:128: prefix it, and drop the trailing " A" from line 129, which continues the tag. This is Godot's SceneTree::process order (process_frame and deferred calls before NOTIFICATION_PROCESS and process_tweens), behind _NextGate.
The tag changes offscreen_window.gd's bytes, so in the same commit re-pin both of its entries in scripts/gate/display-run.mjs watchedTools (lines 171 and 182) to the new `shasum -a 256 sketches/core-loop/tools/offscreen_window.gd`. Show `node --test scripts/gate/display-run.test.mjs` red after the tag and before the re-pin, and green after. No other tagged file is hash-pinned.
- **Part 2: strip the rest of tools/ and move the pins that hash those files.** Run `node scripts/strip-comments.mjs sketches/core-loop/tools`, then `git checkout -- sketches/core-loop/tools/blender/dig_stone/target_bed4.gdshaderinc` (see leave). This deletes the remaining 263 .gd lines in 11 files. Among them are all 41 of park_bake.gd's lines, all 189 of park_graph.gd's (including the three '# --- ' section rules, which are not P-C markers) and all 24 of water_flow_stills.gd's. The fragments deleted rather than tagged: clip_dump.gd:3 and qa/invisible_walls.gd:3 (each tool's printerr already states the quirk), qa/snag_sweep.gd:3 (snag_probe holds the code), vertex_colour_probe.gd:3, grade_probe.gd:2, offscreen_probe.gd:3-5, ace_bounce.gd:67 (about the game's own audio.gd, not an outside quirk) and the `godot --headless` usage lines.
In the same commit, re-pin:
(a) scripts/gate/display-run.mjs watchedTools: water_flow_stills.gd (line 169) and offscreen_probe.gd (line 178), each new value from `shasum -a 256` of the stripped file. dam_look_capture.gd stays unchanged; it has no comment.
(b) The park bakes, regenerated rather than hand-edited. With a scratch HOME, run `$GODOT_BIN --headless --path sketches/core-loop --script res://tools/park_bake.gd -- --map=<id>` for park_crown, park_dam, park_flume, park_islands, park_pit, park_sinkhole and park_test. Then run `--script res://tools/park_graph.gd -- --map=<id>` for the same seven. Order matters: park_graph.gd:167 refuses a stale bake.
Accept the result only if `git diff --stat 57138f3fb -- sketches/core-loop/assets/park` lists exactly the 14 json files and no .bin, and `git diff -U0 57138f3fb -- sketches/core-loop/assets/park | grep -c '^[-+] '` prints 42: each bake.json changes its tool_sha256 line, and each graph.json changes its bake_sha256 and tool_sha256 lines. Cross-check the bake value against `cat tools/park_bake.gd src/world/park/park_stamps.gd | shasum -a 256`, and each graph bake_sha256 against `shasum -a 256` of its new bake.json. If any .bin or other field moves, restore assets/park and stop with BLOCKED.
The brief must lift hard limit 1 for exactly these 4 display-run strings and these 21 json lines. The reasons go in the commit message, and no dated comment goes beside a pin.

**Left, with reasons.**
- tools/blender/dig_stone/target_bed4.gdshaderinc (10 lines). It is a verbatim vendored copy from 515f919 (README.md:45, assets/models/dig_stone/manifest.json shared_bed_source), and stone_material.py embeds it, comments included, in assets/materials/dig_stone/stone.tres. Stripping it breaks the 'verbatim' claim, and rebuilding stone.tres to match changes an asset for no player gain. It is a kept snapshot under the writer rules. It stays as the only file the tools dry run still counts.
- The .py and .sh files under tools/ (389 .py, 8 .sh). The judge's KINDS are only .gd, .gdshader, .gdshaderinc and .mjs, so they are outside LEAD-170 as built.
- tools/bot_driver.gd and every tools/bot_* or traversal file (B8). bot_driver.gd holds 0 comments, so nothing there is left undone.
- Already-stale line references in design-v3/park/stages/2-park_flume.md:436 (park_graph.gd:87-90) and 6-park_crown.md:60 (park_bake.gd:205). They were stale before this slice, and editing them is prose work for another unit. The survey files and perf-lab/ledger.md that cite tools lines are dated records, never edited.
- artifacts/proof/w44-water-flows/capture.json:7 (old offscreen_window hash). It is a dated evidence record and nothing reads it.
- park_park_flume_test.gd's opt-in `--docs` mode, which sha256-pins tools/traversal_line.gd and hashes every file under src and tools against receipt manifests outside the repo. It runs only with --docs, every src/tools change (G23's included) already makes it stale, and it is not in the default run.

**Done looks like.** Dry-run figures come from the Python port; the writer gives the real ones. Done means:
1. At the base, `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tools` prints the 17 per-file lines and `total sketches/core-loop/tools: would delete 282 in 17 of 135 files`, with no `refused` line.
2. After part 1 it prints `would delete 273 in 11 of 135 files`. After part 2 it prints only `sketches/core-loop/tools/blender/dig_stone/target_bed4.gdshaderinc 10` and `would delete 10 in 1 of 135 files`.
3. `node scripts/strip-comments.mjs --candidates sketches/core-loop/tools` prints 18 candidates in 15 files at the base (it misses snag_sweep.gd:3) and 0 after part 2.
4. `git grep -c -P '^\s*#' HEAD -- 'sketches/core-loop/tools/*.gd'` prints only the nine quirk lines, in the six part-1 files.
5. `node scripts/token-diff.mjs --base 57138f3fb` on the clean tree after each commit shows no code token change in any tools .gd. Its only changed values are the four watchedTools hash strings in scripts/gate/display-run.mjs.
6. The park diff is exactly 14 json files, 42 changed lines and no .bin.
7. The coordinator's added-comments check lists exactly the nine part-1 lines.
8. `node --test scripts/gate/display-run.test.mjs` passes, after being shown red when a tag lands without its re-pin. `node --test scripts/sketch-lint.test.mjs scripts/strip-comments.test.mjs scripts/gate/model-receipts.test.mjs` pass.
9. One plain `npm run sketch:fast -- --base 57138f3fb` passes, then `npm run sketch:lint` (no list grown), `npm test`, `npm run lint:js` and `npm run format:check`.

**Focused tests.**
- tests/park_bake_fresh_test.gd
- tests/park_bake_spike_test.gd
- tests/park_apron_rim_test.gd
- tests/park_graph_test.gd
- tests/park_park_crown_test.gd
- tests/park_park_dam_test.gd
- tests/park_park_flume_test.gd
- tests/park_park_islands_test.gd
- tests/park_park_pit_test.gd
- tests/park_park_sinkhole_test.gd
- tests/park_zones_test.gd
- tests/park_pockets_test.gd
- tests/park_landmark_sight_test.gd
- tests/landmark_impostor_test.gd
- tests/w50_map_w1_roboquest_test.gd
- tests/w50_map_w2_roboquest_test.gd
- tests/w50_map_w3_roboquest_test.gd
- tests/w50_all_worlds_map_standard_test.gd
- tests/invisible_walls_test.gd
- tests/flume_post_walls_test.gd
- tests/snag_sweep_test.gd (slow, about 133 s)
- tests/frame_smoothing_test.gd
- tests/world_grade_test.gd
- tests/world_look_acts_test.gd
- tests/mix_rows_test.gd
- tests/stage_entry_budget_test.gd
- tests/test_batch_reset_test.gd
- tests/buff_ledger_test.gd
- tests/dev_boundaries_owners_test.gd
- tests/every_script_compiles_test.gd
- tests/test_tool_owners_test.gd
- tests/unit_suite_test.gd
- node --test scripts/gate/display-run.test.mjs
- node --test scripts/sketch-lint.test.mjs
- node --test scripts/strip-comments.test.mjs
- node --test scripts/gate/model-receipts.test.mjs

**Risks.**
- Regenerating the bakes on the Mac might not reproduce the committed .bin bytes. park_bake_fresh_test already asserts a byte-identical rebake of park_test on both Mac and CI Linux, so the bake is likely safe. The graph is less proven across platforms. The guard in part 2 (14 json files, 42 lines, no .bin) catches it; if it trips, stop rather than commit new .bin files.
- The display-run.mjs watchedTools hashes came from 365713fa6, 'Refuse unqualified Mac captures before launch'. They mark tool versions qualified to draw off-screen on the Mac. Re-pinning them asserts that a comment-only change keeps that qualification; the token-diff is the evidence. The fallback, if the coordinator wants a re-measurement, is to leave water_flow_stills.gd, offscreen_probe.gd and offscreen_window.gd untouched: 29 lines, two of them quirks.
- Possible same-file overlap with G24: display-run.mjs imports and uses acquireSlot from scripts/lib/machine-lock.mjs (lines 8, 68-71, 214). If G24 changes that call, it edits the same file as G26's re-pin, in a different hunk (lines 164-185), so the merge is likely clean.
- Possible adjacent hunk with B8: if B8's split creates a tools file with static state, it must register it in tools/test_batch_driver.gd _reset() (line 170 on). G26 edits only lines 128-129 of that file.
- No overlap with G25 (scripts/sketch-fast.mjs) or T10 (scripts/gate/sitting-producers.test.mjs and tally.mjs). G25 changes how sketch:fast plans, so the plain call's picks may differ if G25 lands first; the focused list above covers that.
- The judge's continuation rule makes the part-1 trims load-bearing. collision_sweep.gd:445 and test_batch_driver.gd:128 must stay without a closing period for their next line to stay kept. perf_bench.gd:187 and snag_probe.gd:76 must end in '.' so no later line is swept in.

**Not settled.**
- Every count comes from a Python port of the judge run over a git archive of 57138f3fb, since the brief said not to run node. The real dry run should match (282 in 17 of 135), but a tokenizer difference in strings or triple quotes could move a span. The writer gives the real figures.
- Whether vertex_colour_probe.gd:3 should be kept as a quirk. Godot's Compatibility renderer ignoring vertex_color_is_srgb is a real engine quirk, but the surviving fragment cannot become a whole sentence by trimming alone. Restoring it needs new words from `git show 3b36414a0^:sketches/core-loop/tools/vertex_colour_probe.gd` lines 11-13, which the brief would have to allow by name. The plan deletes it; the tool's report already records the rendering method and an srgb column per site.
- How the last LEAD-170 slice (the lint rule with no list) handles target_bed4.gdshaderinc, a vendored verbatim copy the judge reads. Options: strip it and rebuild stone.tres with stone_material.py, or rename the vendored file to a kind the judge does not read and update stone_material.py. This is not decided here.
- LEAD-170's '215 in tools' does not reconcile with 272 .gd lines plus 10 in the include, at both 50e0c0020 and 57138f3fb. The pool row should be corrected when G26's row is written.
- I did not check how long park_graph.gd takes per map. Its tests (park_graph_test about 16.5 s, park_park_flume_test about 23 s) suggest seconds, not minutes.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- B8 overlap is wider than the scope says. Five G26 files call the bot driver or register bot tools. tools/perf_bench.gd:4,226-234,283,860 call BotDriver.new, BotDriver.class_index_for, _driver.class_index, _driver.start() and _driver.source.hold. tools/ace_bounce.gd:4,78 and tools/interp_audit.gd:4,76 call BotDriver.new. tools/qa/collision_sweep.gd:7 preloads BotDriver. tools/test_batch_driver.gd:87,90,258-268 resets BotProfile, BotFairness and SimClock.threaded_in_bot_runs. If B8's split moves a BotDriver public call, B8 edits these same files. The hunks are apart (G26 touches perf_bench:187, ace_bounce:67, interp_audit:62, collision_sweep:445, test_batch_driver:128-129), so a merge should be clean, but the brief must name the shared files. Found with `git -C <probe> show 57138f3fb:sketches/core-loop/tools/<f>.gd | grep -c -P 'bot_|Bot[A-Z]|traversal_line|band_|posture'`: ace_bounce 2, interp_audit 2, perf_bench 9, qa/collision_sweep 21, test_batch_driver 6, the other 11 files 0.
- The scope lists the display-run.mjs hashes but not the rule that governs them. .agents/skills/scrapkeep-verify/references/picture-proof.md:94-98 (live) says a tool qualifies by adding its SHA-256 to watchedTools 'with the kept watcher result from its offscreen run'. Re-pinning water_flow_stills.gd, offscreen_probe.gd and offscreen_window.gd therefore re-qualifies them. Either the writer keeps a new watcher result from `node scripts/gate/display-run.mjs --offscreen ...` on the Mac, or the brief rules that a comment-only change, shown by a clean token-diff, keeps the qualification. No test breaks either way.
- No test guards the water_flow_stills.gd entry (display-run.mjs:166-172). scripts/gate/display-run.test.mjs copies only offscreen_probe.gd, dam_look_capture.gd and offscreen_window.gd (line 27) and runs only the PROBE chain. A wrong re-pin at line 169 would pass every check and only refuse a later Mac capture. The writer must show `shasum -a 256` of the stripped file equal to the new string. Found with `grep -n water_flow scripts/gate/display-run.test.mjs`: 0 hits.

**Claims in the scope that are wrong.**
- Done item 7 and part 1 say 'nine lines'. The diff edits 8 comment lines: interp_audit:62, offscreen_window:3-4, perf_bench:187, collision_sweep:445, snag_probe:76 and test_batch_driver:128-129. Nine quirk lines survive, because collision_sweep.gd:446 is kept unchanged as a continuation. So the coordinator's added-comments check should list 8 changed lines, not 9. Item 4's nine surviving lines is right; I simulated it and the files hold 1, 2, 1, 2, 1, 2.
- 'Regenerated rather than hand-edited' is presented as the safe route, but it is the riskier one. It rewrites .bin files and float-bearing graph.json bodies on the Mac. Hand-editing the 21 values carries no such risk. The repo's own tests already prove that an edit touching only the hashes equals the tool's output: park_bake_fresh_test.gd:38-43 asserts that a fresh bake of park_test, bake.json included, is byte-identical to the committed one, and park_graph_test.gd:51-56 does the same for graph.json and graph.bin. The precedent 452f5c0ac re-pinned exactly 14 json files and 42 lines this way. The scope's fallback (on a tripped guard, restore and stop BLOCKED) is needlessly strict; hand-editing removes the trip.
- offscreen_window.gd:3, 'The launcher selects the embedded display before Godot initializes its main window.', describes the project's own launcher (display-run.mjs passes the embedded display and SCRAPKEEP_OFFSCREEN). It is not an outside quirk, so tagging it invites a send-back under CONTRIBUTING 'Editing conventions'. Line 4, the Cocoa startup-flash quirk, stands alone as one sentence. Recommend deleting line 3 and tagging only line 4. That makes the new offscreen_window.gd hash differ from the one below; take it from shasum.
- The '... of 135 files' figures in done items 1-2 hold only while B8 adds no tools file. Each new .gd it creates raises the denominator.
- The scope's counts are otherwise confirmed. I ran the real judge and codemod (node, on a `git archive 57138f3fb scripts sketches/core-loop/tools sketches/core-loop/src/world/park` copy in my scratch folder; nothing ran in the repo). The base dry run gives 282 in 17 of 135 with no refused line, and --candidates gives 18 in 15. After the part-1 tags it gives 273 in 11. After the strip plus restoring target_bed4 it gives 10 in 1, and --candidates gives 0 in 0.

**Overlap with the unit in flight.**
- G23 (6d0123ea4): none. `git diff --name-only 57138f3fb...6d0123ea4 -- sketches/core-loop/tools scripts sketches/core-loop/assets sketches/core-loop/src/world/park` lists only src/world/park/park_recipes.gd and park_terrain.gd. Neither is in park_bake's TOOL_FILES (park_bake.gd, park_stamps.gd) or park_graph's (tools/park_graph.gd, src/world/park/park_graph.gd, park_placement.gd). The three hashed src files hold 0 '#' at 57138f3fb. G26 edits no src file and no test.
- B8: shares tools/test_batch_driver.gd, which B8 may need to add a _reset() registration to. It may also share perf_bench.gd, ace_bounce.gd, interp_audit.gd and qa/collision_sweep.gd if B8 moves any BotDriver public call (see missed_callers). Different hunks. bot_driver.gd holds 0 comments.
- G24: same file, different hunk. scripts/gate/display-run.mjs imports acquireSlot from scripts/lib/machine-lock.mjs. If G24 changes that call, it edits around lines 8, 68-71 and 214; G26 edits only the hash strings at 169, 171, 178 and 182.
- G25: no file overlap. If it lands first, the plain sketch:fast call may pick different tests for the 14 assets/park json files. The focused list covers that.
- T10: no overlap (scripts/gate/sitting-producers.test.mjs and tally.mjs).

**The plan the check recommends.** This keeps the scope's two parts with three changes, and leaves the same code.

(1) Part 1: tag only offscreen_window.gd:4 and delete line 3 (it describes the project's own launcher). The other tags and trims stay exactly as scoped. I simulated them with the real judge: 273 spans in 11 of 135 files remain, and the tagged lines judge as quirk.

(2) Part 2, park pins: hand-edit the 21 hash values with the edit tool instead of re-running park_bake.gd and park_graph.gd, so nothing writes a .bin or a graph.json body. The values are fixed, because park_bake.gd and park_graph.gd get no part-1 edit and the codemod is deterministic. I computed them on the stripped copy:
- every bake.json tool_sha256: bdfc51902a21b88dd2f10a8faeb835e61af39f2b1179e681cced35b3e91e9ad9
- every graph.json tool_sha256: a25dee3ab15a359d4c590fb9a8756dfec5673e91e43a4308bbb3978952c38af5. I rebuilt the hashed text exactly: it is '["headframe", "sinkhole", Vector3(0, 0, -38), 21.0, 40.0]', which reproduces the old value 00314c58.
- graph.json bake_sha256 for park_crown a954d487..., park_dam b1b61453..., park_flume b2a515f6..., park_islands ce7dde72..., park_pit e40115bb..., park_sinkhole 90aa6a0b..., park_test 962dcdb4... (full values are `shasum -a 256` of each edited bake.json).

The writer takes each value from the red freshness message ('the tool is <sha>') and from shasum, and checks it against these. park_bake_fresh_test and park_graph_test then prove the edit equals a fresh run, byte for byte, for park_test. The seven freshness tests cover the rest.

(3) display-run.mjs, on a stripped copy: water_flow_stills.gd ad222784e5e2bf3d10c0e94ea7986de5b9fe9851740196e222432fad852a8ae3, offscreen_probe.gd 0092a93c7ec1f5672207863110d3760b5a2c130f5a697895cb9171c9161fc0b1, dam_look_capture.gd unchanged at e05fe9d3.... offscreen_window.gd comes out at 6deb1f8c9d60e0a13821867acd4c6d40246c6eb0d8adb8f3fee8402137147556 with both lines tagged as the scope has it. With change (1) it differs; take it from shasum.

Leaving target_bed4.gdshaderinc, the .py and .sh files and the stale .md line references is right as the scope says. Leaving water_flow_stills, offscreen_probe and offscreen_window (29 lines) only shifts the work to the final lint slice, so do them now.

**What the brief must carry.**
- Lift the comment rule for exactly the 8 changed comment lines, or 7 if offscreen_window.gd:3 is deleted. collision_sweep.gd:446 stays unchanged as a continuation. The coordinator's added-comments list should match that count.
- Lift hard limit 1 for exactly the 4 watchedTools strings in scripts/gate/display-run.mjs (lines 169, 171, 178, 182) and the 21 hash lines: tool_sha256 in each of the seven assets/park/*/bake.json, and bake_sha256 plus tool_sha256 in each of the seven graph.json. Give the expected values from better_plan as a cross-check. Take each value from the tool's own freshness message or shasum. Hand-edit the values; do not regenerate. The guard is `git diff --stat 57138f3fb -- sketches/core-loop/assets/park`: 14 json files, 42 changed lines, no .bin.
- If merging origin/entropy/gate brings any change to tools/park_bake.gd, tools/park_graph.gd, src/world/park/park_stamps.gd, park_graph.gd, park_placement.gd or src/combat/warden_swarm.gd's five constants, recompute all 21 park values.
- Decide the watchedTools qualification. picture-proof.md:96-98 asks for a kept watcher result from an offscreen run. Either the writer runs `node scripts/gate/display-run.mjs --offscreen res://tools/offscreen_probe.gd` and the water_flow_stills capture on the Mac and keeps the result under artifacts/local/, or the brief rules that a clean token-diff of a comment-only change keeps the qualification. Say which.
- Show `shasum -a 256 sketches/core-loop/tools/water_flow_stills.gd` equal to the new string at display-run.mjs:169, since no test covers that entry. Show display-run.test.mjs red after the offscreen_window/offscreen_probe change and before the re-pin, then green.
- Name B8's possible shared files: tools/test_batch_driver.gd, perf_bench.gd, ace_bounce.gd, interp_audit.gd and qa/collision_sweep.gd (all BotDriver callers or bot reset registrations). Name G24's shared file: scripts/gate/display-run.mjs. If either lands first, merge and keep both sides.
- Report the real dry-run figures and state the 'of N files' denominator at the merged tip, since B8 may add tools files. Expected: 282 in 17 of 135 at the base, 273 in 11 after part 1 (272 in 11 if offscreen_window.gd:3 is deleted), 10 in 1 at the end (target_bed4 only), and --candidates 18 in 15 at the base, 0 in 0 at the end.
- Add to the focused list the tests that preload tools/park_graph.gd and read the committed graph, which the plain call will pick anyway: dam_gates_test, destructibles_world1_test, isle_tip_test, park_fight_bowl_test, park_landmarks_test, park_mind_quote_once_test, park_over_greybox_test, park_warden_hardpoints_test, pocket_draw_test, map_sheet_capture_test.
- Leave target_bed4.gdshaderinc as is. stone_material.py:10 embeds it verbatim in assets/materials/dig_stone/stone.tres, and manifest.json and README.md:45 say it is vendored verbatim from 515f919. Restore it with `git checkout --` after the codemod, or run the codemod on the 11 files by name.
