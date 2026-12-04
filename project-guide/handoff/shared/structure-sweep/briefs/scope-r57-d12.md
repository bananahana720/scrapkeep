# Scope of unit D12, round 57

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** D12: Markdown pointers in code and data. First slice: no `.md` line pointer (`PAGE.md:N` or `PAGE.md#LN`) left in sketches/core-loop/src or sketches/core-loop/tools, each one renamed to the section it cites, and a sketch-lint rule that refuses a new one (LEAD-350).

**Why.** The lead holds at the tip 80ed26881. The counts:

- **Every `.md` mention in code and data:** `git grep -n -P '\.md\b' 80ed26881 -- 'sketches/core-loop/*.gd' '*.mjs' '*.js' '*.json' '*.tres' '*.tscn' '*.py' 'scripts/*.mjs' '*.js' '*.json' '*.py' '*.sh'` printed 2584 lines.
  - By folder: assets 1377 (registry.d 654, the folded registry.json 654, asset_budgets.json 17), tests 508, tools 153, src 139, design-v3 40 (a docs folder, so out of scope) and scripts 367 (165 of them in `*.test.mjs` fixtures). .tres and .tscn have 0.
  - Each path was resolved against the tree: 1197 resolve directly, 770 resolve by suffix (live relative paths), 369 are absolute (mostly `/home/andrew/...BUILD-SPEC.md` provenance in the registry), 11 are ambiguous and 273 resolve to nothing. Most of the 273 are output file names a tool writes (`attack-sheet.md`, `anomalies.md`, `shop-model.md`, `receipt.md`, `table.md`), Node test fixtures, or pages in `artifacts/local` and `/mnt/project-files`.
- **Live pointers a tool reads.** In scripts outside the tests, every repo path resolves or names an output or a `/mnt/project-files` page. No stale live pointer was found, so scripts/ needs nothing.
- **Line pointers, the class the lead names.** `git grep -n -P '\.md(?::|#L)\d' 80ed26881 -- sketches/core-loop/src sketches/core-loop/tools` printed 84 lines in 13 files:
  - kest.json 22, rivet.json 23, tally.json 21 (`source` fields)
  - telegraph_record.gd 1 (`HOLD_REASON`)
  - budget_audit.mjs 9 (`src` strings, which the report prints as "Reference sources:")
  - 8 .py files, 1 each
- **The same search over tests** gives 63 lines: 53 whole-line comments, 4 trailing comments, 3 failure-message strings (pack_stagger_test.gd:214, pack_telegraph_record_test.gd:120, threat_grammar_test.gd:553) and 3 deliberate examples ("plants") in tests/unit/code_citations_case.gd. Over scripts it gives 6, all test fixtures.
- **These pointers are stale, not just fragile:**
  - BIBLE.md:491 is a movement paragraph. "an achievable response" is now line 495, under "A committed attack means what it shows".
  - kest.md:337-339 has moved about 2 lines (the Gliding row is now 339, Cloaked 340).
  - mind.md:127 is now the `active` row; `shrug` is line 129.
  - TRAVERSAL.md:110 now describes the launch crown.
  - anchor_gap.py cites PLAN-w16-plus.md:111-122, a page deleted in 57a8ac7b1 (project-guide/coord/PLAN-w16-plus.md).
- **No reader of the data.** Nothing reads the clip `source` field: hero_assets.gd, mecha_motion.gd and the blender tools pilot_clips.py, check_pilot_clip_cells.py, render_pilot_clips.py, verify_pilot_clips.py and pilot_arm.py have no `source` read. No test pins it. telegraph_record's `reason` is only checked for being non-empty (pack_telegraph_record_test.gd:145).
- **The fix is cheap.** D11 already set the replacement form (`PARK.md section 13, item 3`), and the guard fits next to sketch-lint's L17, which already scans tools .py, .sh and .gd per line for a path.

**Files it would change.**
- sketches/core-loop/src/presentation/clips/kest.json
- sketches/core-loop/src/presentation/clips/rivet.json
- sketches/core-loop/src/presentation/clips/tally.json
- sketches/core-loop/src/combat/telegraph_record.gd
- sketches/core-loop/tools/budget_audit.mjs
- sketches/core-loop/tools/blender/fabricator_hoop.py
- sketches/core-loop/tools/blender/park/anchor_gap.py
- sketches/core-loop/tools/blender/park/tunnels.py
- sketches/core-loop/tools/blender/rig_pose_audit.py
- sketches/core-loop/tools/blender/shell_tarn.py
- sketches/core-loop/tools/blender/warden_reactor.py
- sketches/core-loop/tools/blender/world_one/shell_cannon.py
- sketches/core-loop/tools/blender/world_one/shell_cannon_plates.py
- sketches/core-loop/tests/pack_stagger_test.gd
- sketches/core-loop/tests/pack_telegraph_record_test.gd
- sketches/core-loop/tests/threat_grammar_test.gd
- scripts/sketch-lint.mjs
- scripts/sketch-lint.test.mjs

**Searches it ran.**
- git grep -n -P '\.md\b' 80ed26881 -- 'sketches/core-loop/*.gd' 'sketches/core-loop/*.mjs' 'sketches/core-loop/*.js' 'sketches/core-loop/*.json' 'sketches/core-loop/*.tres' 'sketches/core-loop/*.tscn' 'sketches/core-loop/*.py' 'scripts/*.mjs' 'scripts/*.js' 'scripts/*.json' 'scripts/*.py' 'scripts/*.sh' -> 2584 lines: assets 1377, tests 508, tools 153, src 139, design-v3 40, scripts 367. Each token was resolved against `git ls-tree -r` (11150 files, 435 .md): resolves 1197, suffix-unique 770, absolute 369, ambiguous 11, missing 273
- git grep -c -P '\.md(?::|#L)\d' 80ed26881 -- sketches/core-loop/src sketches/core-loop/tools -> 84 lines in 13 files (kest.json 22, rivet.json 23, tally.json 21, telegraph_record.gd 1, budget_audit.mjs 9, eight .py files 1 each)
- git grep -n -P '\.md(?::|#L)\d' 80ed26881 -- sketches/core-loop/tests -> 63 lines (53 whole-line comments; 10 not starting with #: 4 trailing comments, the 3 strings pack_stagger_test.gd:214, pack_telegraph_record_test.gd:120 and threat_grammar_test.gd:553, and 3 lines of plants in tests/unit/code_citations_case.gd:65-68)
- git grep -n -P '\.md(?::|#L)\d' 80ed26881 -- 'scripts/*.mjs' -> 6 lines, all in fixtures in look-receipts.test.mjs, map-standard-receipt.test.mjs and no-caller.test.mjs
- git grep -h -o -P '"source": "[^"]*\.md(?::|#L)\d[^"]*"' 80ed26881 -- 'sketches/core-loop/src/presentation/clips/*.json' -> 39 distinct values. Every one points into section 5 (The mecha) of kest.md, rivet.md or tally.md; four rivet values also add 'section 3 item 8 at 135'
- git grep -n -P '"source"|\.source\b' over src/presentation, tests, tools and scripts, plus a count of 'source' in tools/blender/{pilot_clips,check_pilot_clip_cells,render_pilot_clips,verify_pilot_clips,pilot_arm}.py -> no reader of the clip-row source field (0 in each blender tool; mecha_motion.gd has none)
- git grep -n -P 'HOLD_REASON' 80ed26881 -> only src/combat/telegraph_record.gd (1 definition, 7 uses as a row reason); the only reader of reason is the non-empty check at tests/pack_telegraph_record_test.gd:145
- git show 80ed26881:BIBLE.md | grep -n achievable -> line 495, not 491
- git log --diff-filter=DR for the missing page names -> storyboards/DECISIONS.md, feature-fit.md, WIRE-OR-CUT.md, PROMPTS.md and design-v2/* deleted in 3a131e64e (23 Nov declutter); PLAN-w16-plus.md deleted in 57a8ac7b1; BREAKDOWN.md in 1fd6c06b7; PERCH-ANCHOR.md, K-UNITS.md and P-UNITS.md never in git
- git grep -n -P 'Reference sources|production-budgets\.md:' 80ed26881 -> budget_audit.mjs:335 prints REFERENCE src into its report; scripts/budget-audit.test.mjs does not assert it
- git grep -c -P '\.md(?::|#L)\d' 80ed26881 -- sketches ':!sketches/core-loop' -> 0 (core-loop is the only sketch)
- git grep -c -P '\.(tsv|log)(?::|#L)\d' 80ed26881 -- sketches/core-loop/design-v3/park/stages -> 5 lines (dam 2, pit 1, sinkhole 1, crown 1)
- git show 80ed26881:scripts/sketch-lint.mjs | grep -o '"L[0-9]+"' -> L1 to L24 are taken; L25 is free

**Parts.**
- **1. Pilot clip tables point at sections, not lines.** In sketches/core-loop/src/presentation/clips/kest.json (22), rivet.json (23) and tally.json (21), rewrite each `source` value of the form `design-v3/pilots/<p>.md:N[,M-K]` in D11's form. Examples: `design-v3/pilots/kest.md section 5 ("One fact, every part of the mecha")`, `design-v3/pilots/rivet.md section 5 ("Gap panels across heft classes") and section 3 item 8`, `design-v3/PILOT-CADENCE.md section 5.3; design-v3/pilots/tally.md section 5 ("Machinery: ...")`. Map lines with the page as it stood when each source line was written, not the page today, because kest.md has already moved 1 to 2 lines. Use `git blame -L` on the json line to get that commit, then the `##`/`###` heading that held the cited line at that commit. Put the mapping in a small script under artifacts/local/, read its output, then apply. Change only the string value and keep the json indentation byte for byte. The sources that already name sections (cannon, roster, sable, tarn) stay as they are.
- **2. HOLD_REASON names the BIBLE section.** In sketches/core-loop/src/combat/telegraph_record.gd:15, replace `(BIBLE.md:491, an achievable response)` with the section name, for example `(BIBLE.md, "A committed attack means what it shows": an achievable response)`. Line 491 is stale; the phrase is at line 495 under that heading. The rows still carry a non-empty reason, so pack_telegraph_record_test's band rule is unchanged.
- **3. budget_audit reference sources name tables.** In sketches/core-loop/tools/budget_audit.mjs, rewrite the 9 REFERENCE[].src strings (lines 23 to 95) so each names a page section and row instead of line lists. Example: `ror2/production-budgets.md Parameters, Survivor rows (per piece)`. All three pages keep their tables under `## Parameters`. This changes only the text of the tool's 'Reference sources:' line, not what the player sees, and scripts/budget-audit.test.mjs does not assert that text.
- **4. Tool docstrings and one cite string.** Rename the line pointer to a section:
- fabricator_hoop.py:9 `LEGIBILITY.md:24,263`
- park/tunnels.py:16 `TRAVERSAL.md:110`, which is stale
- shell_tarn.py:11, warden_reactor.py:39, world_one/shell_cannon.py:15 and world_one/shell_cannon_plates.py:9 `tools/blender/PILOT-RIG.md:72`, which goes to the 'Evidence and limits' section
- rig_pose_audit.py:208 cite string: `design-v3/wardens/mind.md:127` becomes mind.md section 5 (Clips), `shrug` row, since the row is now at 129. Leave `wm:728-734` (not a .md pointer).

park/anchor_gap.py:3 cites a page deleted in 57a8ac7b1. Replace `PLAN-w16-plus.md:111-122` and `Line 122:` with a pointer that still resolves: project-guide/coord/PLAN-w16-plus.md at 57a8ac7b1^, with the quoted item kept. Do not add a new sentence. Check each file with `python3 -m py_compile`.
- **5. Three test failure messages.** Rewrite only the message strings with section names:
- pack_stagger_test.gd:214: `comps/roboquest/enemies-and-telegraphs.md:11`
- pack_telegraph_record_test.gd:120: the same page, line 61
- threat_grammar_test.gd:553: `ATTACK-READS.md:27`

The research page is sketches/core-loop/design-v3/research/comps/roboquest/enemies-and-telegraphs.md. No check, label or value changes. Leave every test comment alone: the comment-removal program (LEAD-170, the T units) removes those, and T28 owns tests/a*.gd.
- **6. Lint rule L25: no .md line pointer in src or tools.** In scripts/sketch-lint.mjs, add `export function lintL25(file, text)` next to lintL17, shaped like it. It reads raw lines, comments included, and returns a finding for every match of D11's form `/[\w/.-]*\.md(?::|#L)\d+/`, with the message "a .md line pointer goes stale when the page moves; name the section". In lintSketch, run it over srcFiles, over a new `sources(path.join(directory, "src"), new Set([".json"]))` (73 files, about 1.4 MB) and over toolFiles (.gd, .mjs, .js, .sh, .py). Do not run it on tests: the D11 plants live there and the comment program owns the 53 comment lines. Do not add it to BASELINE_RULES (no baseline, like L17).

In scripts/sketch-lint.test.mjs, add one test in the style of the L17 test: a clean text gives [] (a section name and a `.gd:12` pointer); a bad text with `PARK.md:73`, `design-v3/TRAVERSAL.md#L14` and `"source": "design-v3/pilots/kest.md:339"` gives three findings; and `lintSketch("core-loop").filter(rule === "L25")` equals []. The test should fail on the unchanged tree (84 findings) before parts 1 to 4 land, which proves the rule catches them.

Weighed against widening tests/unit/code_citations_case.gd. That case's SourceScan walks only .gd, so it would miss the .py, .mjs and .json pointers this slice removes. L25 covers every file type and runs in the pre-push hook.

**Left, with reasons.**
- The 53 whole-line and 4 trailing test comments with .md line pointers (PARK.md:77, PARK.md:529, comps/...md:NN, tally.md:377 and others). The comment-removal program (LEAD-170, units T26 to T28) removes them. tests/attachment_layer_test.gd:12/14/27 belongs to T28 this round.
- The 3 plant lines in tests/unit/code_citations_case.gd:65-68. They are deliberate examples for D11's guard.
- Node test fixtures with fake .md paths and line pointers (look-receipts.test.mjs, map-standard-receipt.test.mjs, no-caller.test.mjs, gate.test.mjs and others). They are not pointers a reader follows.
- Live pointers in scripts/ (check-agents, check-skills, check-docs, dated-records.json, gate/*.mjs output names, model-receipts.mjs references/*-coverage.md). All resolve or name an output. model-receipts.mjs is G45's file this round.
- The provenance strings in registry.d and registry.json: 654 lines each; 181 registry.d lines point at /home/andrew, artifacts/local or /mnt. The Blender recipes' registry fragments write them (dam_dressing.py, flume_works.py, props/kit.py, camp/registry_fragment.py and others), so editing the json alone would drift when a recipe is run again. This is a separate slice if it is worth doing at all.
- Whole-page stale pointers in tools .py docstrings, for a second slice: design-v3/park/storyboards/DECISIONS.md in camp/_camp.py and park/landmarks.py (deleted 3a131e64e), PROMPTS.md in item_panels.py (deleted 3a131e64e), alpha-status/placeholders/BREAKDOWN.md in park/kickers.py and park/lavachannels.py (deleted 1fd6c06b7), design-v3/park/PERCH-ANCHOR.md in park/props/kit.py (never in git), worlds-2-3-storyboard.md, research/lore-makers-2026-10-09.md (5 files), artifacts/local/.../gaps_*.md (13 files) and BUILD-SPEC.md (3 files).
- tarn.json's 11 `OPUS-FULL-3D-VISUAL-REVIEW.md section 1.5 (scratch/w46-gate-handoff/art at f624aeaea)` sources. They name a branch and a commit, not a line, so they are not stale.
- The .tsv and .log line pointers on the park stage pages (5 lines: dam 2, pit 1, sinkhole 1, crown 1) and the 1191 .md line pointers in 47 design-v3 pages outside park/stages. Those are docs, for a later D unit, for example by widening LINE_CITATION in code_citations_case.gd for the stage pages.
- docs/decisions.tsv (42 lines). It is under docs, out of scope.

**Done looks like.** The unit is done when all of these hold:
- `git grep -n -P '\.md(?::|#L)\d' HEAD -- sketches/core-loop/src sketches/core-loop/tools` prints nothing (it prints 84 lines at 80ed26881).
- Each rewritten pointer names the section that held the cited line when the pointer was written.
- `npm run sketch:lint` passes with rule L25 wired, and the L25 test in scripts/sketch-lint.test.mjs fails on 80ed26881's tree and passes on the branch.
- Nothing a player sees, hears or plays changes: only json string values, one GDScript const string, report text, docstrings and three test messages change.
- No test check, label or expected value changes, and no comment is added.
- The plain `npm run sketch:fast -- --base origin/entropy/gate` call, `npm run sketch:lint`, `npm test`, `node scripts/ci/format-changed.mjs --base origin/entropy/gate` and `npm run lint:js` are green.
- The pull request lists the leftovers above as follow-up leads.

**Focused tests.**
- node --test scripts/sketch-lint.test.mjs
- node --test scripts/budget-audit.test.mjs
- npm run sketch:lint
- python3 -m py_compile on the 8 changed .py files
- sketches/core-loop/tests/pack_telegraph_record_test.gd
- sketches/core-loop/tests/pack_stagger_test.gd
- sketches/core-loop/tests/threat_grammar_test.gd
- sketches/core-loop/tests/telegraph_timing_pack_test.gd
- sketches/core-loop/tests/pilot_clips_kest_test.gd
- sketches/core-loop/tests/pilot_clips_rivet_test.gd
- sketches/core-loop/tests/pilot_clips_tally_test.gd
- sketches/core-loop/tests/kest_clacker_test.gd
- sketches/core-loop/tests/unit/code_citations_case.gd (through its unit runner)
- one plain npm run sketch:fast -- --base origin/entropy/gate

**Risks.**
- Mapping the clip line pointers by today's page would put some rows in the wrong subsection: kest.md has already moved 1 to 2 lines. The writer must map by the page at the commit that wrote each source (git blame on the json line).
- A whole-file rewrite of a clip json, for example by JSON.stringify, could change formatting or key order. Edit string values in place only, and confirm `git diff --stat` shows only `source` lines.
- Rule-number clash: if G46 or another unit in this round adds a sketch-lint rule, both may take L25. The coordinator should land D12 after any such unit or assign the number. Both scripts/sketch-lint.mjs and scripts/sketch-lint.test.mjs are long, shared files, so a merge may need a small rebase.
- lintWords (the words-on-screen part of sketch-lint) reads src strings. The new HOLD_REASON wording should add no NAMES.md term; the lint run settles it.
- The L25 real-tree assertion calls lintSketch('core-loop') inside the Node test, as the L17 test already does, so it costs one extra full lint pass in that test file.

**Not settled.**
- Whether clip sources should name only the `##` section number (`kest.md section 5`, the least text and the most stable) or also the `###` subsection title. I lean toward number plus title where the cited lines sit under a `###`, to match D11, but it is the writer's call in the pull request.
- The exact sections for the 9 budget_audit sources and the enemies-and-telegraphs.md lines 11 and 61 messages. I confirmed that ror2 production-budgets.md lines 37, 52, 65 and 79 are still the Survivor rows under `## Parameters`; I did not check every gunfire or roboquest line.
- LEGIBILITY.md:263 in fabricator_hoop.py: I did not settle which section it meant (line 24 is still the Slate row).
- Whether G46's files include scripts/sketch-lint.mjs. Its leads (LEAD-147, 149, 217, 349) name tests/unit/*_case.gd guards, so overlap looks unlikely but is not confirmed.
- Overlap with this round's other candidates, at the file level. None with C22 or C23 (src/combat reaches and `_parts`; telegraph_record.gd holds neither), G45 (model-receipts.mjs, untouched), T27 (the 3 tests print bracketed or t.gd results, none of the 14 bare 'FAIL ' printers), T28 (tests/a*.gd, untouched) or in-flight T25 (sketch-fast.mjs, tree_bot_test, seed_replay_test, selection-mutation.test.mjs, all untouched). D12 can land in any order, except after any unit that also adds a lint rule.
- No Godot or Node run was made. Everything above was settled by reading at 80ed26881.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- No claim is wrong enough to break the plan. Small corrections: the 12 GiB cap that shell_tarn.py, warden_reactor.py, shell_cannon.py and shell_cannon_plates.py cite as PILOT-RIG.md:72 is now on line 74 of sketches/core-loop/tools/blender/PILOT-RIG.md. Line 72 is about mirrored references. Both lines sit under '## Evidence and limits' (line 66), so the section the scope picked is right.
- The scope says each clip pointer must be mapped with git blame because the pages moved. That is mostly unneeded. At the tip, every cited line sits inside '## 5. The mecha' with room to spare: kest.md section 5 runs from line 322 to 371 and the cites from 325 to 360; rivet.md runs from 249 to 284 and the cites from 251 to 277; tally.md runs from 240 to 273 and the cites from 246 to 264. At the ### level, only rivet.md:257 (two lines below the 255 'Machinery' heading) and tally.md:246 (two lines below the 244 'Machinery' heading) are close enough to a heading to need a git blame check. Every other cite is at least 4 lines from a boundary, apart from rivet.md:267, which is the 'Gap panels' heading itself.

**Overlap with the unit in flight.**
- None with T25. scripts/sketch-fast.mjs, tests/tree_bot_test.gd, tests/seed_replay_test.gd and scripts/ci/selection-mutation.test.mjs are not touched.
- None with C22. cancel_attack appears only in src/combat/consumable_runtime.gd and flail.gd.
- None with C23. The `_parts` reaches are in crew_fitter.gd, roster_dig.gd, arena_bowl_dress.gd, bake_warm.gd, rescue_site.gd and tests/bake_warm_test.gd; telegraph_record.gd holds none.
- None with G45 (scripts/gate/model-receipts.mjs).
- None with T27. The 14 files with a bare print("FAIL ...") are discovery_part_card, discovery_rest_onscreen, dress_mhl_assets, launch_ring_ramp, launch_ring_real_ball, part_levels, relay_charge, shot_bits_live, shot_bits, slot_growth_sweep, stack_sweep, survival_count, w45_evolutions and w45_visual_flair. pack_stagger_test has 0 FAIL prints and pack_telegraph_record_test has 0. threat_grammar_test prints the bracketed form '[label] detail -> FAIL'.
- None with T28. D12 leaves tests/attachment_layer_test.gd:27 to T28.
- Possible clash with G46 on scripts/sketch-lint.mjs and scripts/sketch-lint.test.mjs. The pool has no lead about card-number pins, so I could not tell which leads G46 takes. If it takes LEAD-168 (the L23 gaps in sketch-lint), both units edit the same two long files and may both take rule number L25. Land D12 after G46, or have the coordinator assign the rule number.

**The plan the check recommends.** The plan stands. Three changes would make it smaller:
(1) Clip sources: rewrite each value mechanically as '<page> section 5' plus the ### title read from today's page. Run git blame only on rivet.md:257 and tally.md:246. Drop the stale prose pointer 'at 135' from the 7 rivet values: section 3 item 8 is now line 137, so '(section 3 item 8)' is enough.
(2) Tool docstrings and budget_audit: the least text is to drop the ':N[,M]' suffix and keep the page plus the qualifier already there. Examples: 'ror2/production-budgets.md Parameters (survivor, per piece)'; 'tools/blender/PILOT-RIG.md, Evidence and limits'. This needs no new sentence.
(3) L25 test: the real-tree assertion `lintSketch('core-loop').filter(L25)` would be the 9th full lintSketch call in sketch-lint.test.mjs, and it duplicates `npm run sketch:lint`, which already fails on any L25 finding because L25 has no baseline. Keep the synthetic clean and bad case. Add the real-tree check only to match the L17 test's pattern.
Other parts:
- anchor_gap.py: the page at 57a8ac7b1^ holds lines 111 to 122 under '## Placeholder burn-down rows (PR #32 thread, 2026-10-17 04:34Z)', and line 111 opens the 'ANCHOR-SWAP contract (PR #32 88293d7)'. Name that contract and the deleted page with the commit, and replace 'Line 122:' as well.
- No reader or pin breaks:
  - Nothing reads a clip row's `source`: mecha_motion.gd reads only fact, motion, node, start and bone, and its skip lines never carry the source.
  - No registry entry or test holds a hash of the recipe .py files. pilot_cannon.py hashes shell_cannon.py only into an output receipt.json.
  - lintWords' SOURCES list does not include telegraph_record.gd or the clips.
  - HOLD_REASON's only reader is the non-empty check at pack_telegraph_record_test.gd:145.
  - budget-audit.test.mjs does not assert the 'Reference sources' line.
  - No file the unit changes is listed in dated-records.json.

**What the brief must carry.**
- Searches I re-ran at 80ed26881, with counts:
- `git grep -c -P '\.md(?::|#L)\d'` over sketches/core-loop/src and sketches/core-loop/tools gives 84 lines in 13 files, as the scope says.
- The same search over tests gives 63 lines.
- Over scripts/*.{mjs,js,json,py,sh} it gives 6 lines.
- Under src there are 73 .json files, 1,401,905 bytes in all.
- Clip sources:
- Every cited line sits in '## 5. The mecha' of kest.md (322 to 371), rivet.md (249 to 284) or tally.md (240 to 273).
- At the ### level, check only rivet.md:257 and tally.md:246 with git blame.
- Remove 'at 135' from the 7 rivet values: section 3 item 8 is now line 137.
- Edit the string values in place only. `git diff` must show only `"source":` lines.
- The pose-row `source` objects ({"sheet": ...}) in kest.json are not line pointers; leave them alone.
- HOLD_REASON (telegraph_record.gd:15): do not put unescaped double quotes inside the GDScript string. Write the section name plainly, for example `(BIBLE.md, A committed attack means what it shows: an achievable response)`. 'an achievable response' is now on line 495, under the line-493 heading. Line 491 is under 'Movement, camera and active aim'.
- Tool docstrings:
- PILOT-RIG.md: the 12 GiB cap is line 74, in 'Evidence and limits'.
- LEGIBILITY.md:24 is the Slate row under '### The colour law'.
- LEGIBILITY.md:263 is blank today. It is probably the mint 'your verb works' item (now line 270); confirm with git blame at 80c384af3, the commit that last changed fabricator_hoop.py line 9.
- TRAVERSAL.md:110 is now under '### On the admitted line (after wave R2), 2026-10-02' and describes the launch crown, so map it with git blame on tunnels.py:16.
- mind.md: the shrug row is line 129, under '## 5. Clips'.
- Leave `wm:728-734` as it is.
- anchor_gap.py: name the 'ANCHOR-SWAP contract (PR #32)' under '## Placeholder burn-down rows' of project-guide/coord/PLAN-w16-plus.md at 57a8ac7b1^. Replace 'Line 122:' too. Write no ':N' after the page name, or L25 will flag it.
- Follow-up lead, out of scope because it is a docs page: design-v3/PILOT-CLIPS.md lines 303 and 516 cite the same stale `PILOT-RIG.md:72`.
- L25 must stay out of BASELINE_RULES. If it goes in, the baselineFrom expected-key list in sketch-lint.test.mjs (around line 726) must change. Do not run L25 over tests: the plant at tests/unit/code_citations_case.gd:65-68 would trip it.
- sketches/core-loop/tools/budget_audit.mjs matches neither format-changed's JS_FILE regex (it only matches top-level src, server, scripts, tests and tools) nor the lint:js paths. Check it with `node --check` and `node --test scripts/budget-audit.test.mjs`.
- Overlap with G46 on scripts/sketch-lint.mjs is unresolved. The pool has no lead about card-number pins. If G46 takes LEAD-168 (the L23 gaps), the coordinator sets the rule number and the landing order.
- Run every command in the foreground. The writer confirms the base with `git rev-parse HEAD` before the first write.
