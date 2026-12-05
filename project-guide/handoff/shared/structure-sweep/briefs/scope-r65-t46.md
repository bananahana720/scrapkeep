# Scope of unit T46, round 65

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T46: the top-level tests whose names start with wa, wh or wi keep only the comments the comment rule allows (LEAD-170, next slice)

**Why.** LEAD-170 strips the test comments one slice at a time, so its last step can turn on a lint rule with no exception list. At tip dbd9b0ace the 48 files `sketches/core-loop/tests/wa*_test.gd`, `wh*_test.gd` and `wi*_test.gd` hold 804 comment lines the codemod deletes, in 47 files. No line is refused, and `wav_io_test.gd` has nothing to delete. The slice is small and low risk:
- It has no trailing or inline comment, so the codemod inserts nothing.
- No `--comment-readers` row comes from it.
- No BATCH_SOLO word is in its comments.
- No `# fast-lane sources:` or `# lint:` header is in it.
- No Markdown page cites one of its comments.

The plain sketch:fast picks only 11 tests, about 5 s of test time. One true outside quirk needs a tag: the ResourceLoader import-cache note in `warden_reactor_asset_test.gd`. One writer can finish the whole slice in one short session, so it needs no first slice.

**Files it would change.**
- sketches/core-loop/tests/waking_attack_fight_test.gd
- sketches/core-loop/tests/waking_attacks_test.gd
- sketches/core-loop/tests/waking_bot_fight_test.gd
- sketches/core-loop/tests/waking_core_key_shadow_test.gd
- sketches/core-loop/tests/waking_fight_test.gd
- sketches/core-loop/tests/waking_floors_test.gd
- sketches/core-loop/tests/wall_grip_test.gd
- sketches/core-loop/tests/warden_anchor_test.gd
- sketches/core-loop/tests/warden_bodies_test.gd
- sketches/core-loop/tests/warden_chunks_look_test.gd
- sketches/core-loop/tests/warden_counter_pulse_test.gd
- sketches/core-loop/tests/warden_driver_ahead_test.gd
- sketches/core-loop/tests/warden_family_test.gd
- sketches/core-loop/tests/warden_form_test.gd
- sketches/core-loop/tests/warden_guard_posture_test.gd
- sketches/core-loop/tests/warden_hook_test.gd
- sketches/core-loop/tests/warden_mantle_surface_test.gd
- sketches/core-loop/tests/warden_meltdown_slag_test.gd
- sketches/core-loop/tests/warden_mind_asset_test.gd
- sketches/core-loop/tests/warden_mind_brace_test.gd
- sketches/core-loop/tests/warden_mind_test.gd
- sketches/core-loop/tests/warden_names_stage_test.gd
- sketches/core-loop/tests/warden_no_light_test.gd
- sketches/core-loop/tests/warden_posture_look_test.gd
- sketches/core-loop/tests/warden_posture_point_test.gd
- sketches/core-loop/tests/warden_posture_sound_test.gd
- sketches/core-loop/tests/warden_posture_test.gd
- sketches/core-loop/tests/warden_ratchet_test.gd
- sketches/core-loop/tests/warden_reactor_asset_test.gd
- sketches/core-loop/tests/warden_reactor_test.gd
- sketches/core-loop/tests/warden_ring_test.gd
- sketches/core-loop/tests/warden_sighted_step_test.gd
- sketches/core-loop/tests/warden_smash_prompt_test.gd
- sketches/core-loop/tests/warden_swarm_asset_test.gd
- sketches/core-loop/tests/warden_swarm_test.gd
- sketches/core-loop/tests/warden_tell_read_test.gd
- sketches/core-loop/tests/warden_variants_test.gd
- sketches/core-loop/tests/warning_bound_containment_test.gd
- sketches/core-loop/tests/warning_bound_park_ground_test.gd
- sketches/core-loop/tests/warning_distance_test.gd
- sketches/core-loop/tests/water_edges_test.gd
- sketches/core-loop/tests/water_flow_test.gd
- sketches/core-loop/tests/way_out_paint_test.gd
- sketches/core-loop/tests/wayfinding_rows_test.gd
- sketches/core-loop/tests/why_callout_test.gd
- sketches/core-loop/tests/wide_picture_test.gd
- sketches/core-loop/tests/windup_rows_test.gd

**Searches it ran.**
- Pool row: `git show ${T}:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -P '^LEAD-170\t'` printed the whole row (open). Its last sentence: on 4 Dec at d769d034f, `--comment-readers` found 18 rows, and the slice that clears the last row changes sketch-fast.test.mjs's CLI test to expect exit 0. This slice clears no row.
- Model pages: r64-t42.md and scope-r64-t42.md at 4b4b7f945, both read in full (method, globs, tags, extra --base-check call, done-looks-like).
- Slice size: `git ls-tree --name-only ${T} -- sketches/core-loop/tests/ | grep -P '^sketches/core-loop/tests/w[ahi][^/]*_test\.gd$'` gave 48 files: wa 45, wh 1 (why_callout), wi 2 (wide_picture, windup_rows). The other w files: w1 2, w4 22, w5 13, we 7, wo 43. `ls` on the three globs in a scratch archive also matched 48.
- Codemod: `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/wa*_test.gd sketches/core-loop/tests/wh*_test.gd sketches/core-loop/tests/wi*_test.gd` on a `git archive` scratch of the tip exited 0. It printed 48 total lines summing to 804 in 47 files, with 0 refused. Only wav_io_test.gd has 0. Largest: warden_anchor 63, wayfinding_rows 57, warden_mind 43, warden_reactor 43.
- Judge (readComments from scripts/lib/comment-lines.mjs, over the 48 files): other 804, machine 3, quirk 0, and no trailing or inline comment. The three machine lines are `# smoke:` headers at line 1 of waking_attack_fight_test, waking_bot_fight_test and warden_counter_pulse_test.
- Marker lines below the first five lines (class other; the runner never reads them): warden_driver_ahead_test.gd:10 `# smoke: timeout=60s` and warden_ratchet_test.gd:171 `# smoke: solo timeout=60s`. godot-test-runner.mjs reads only `source.split("\n", MARKER_LINES)` with MARKER_LINES = 5 (isSolo, isBot, testFixedFps, testTimeoutMs). timeout=60s would be a no-op even in the header, because `Math.max(TIMEOUT_MS=180000, 60*1000)` gives 180 s. batchable reads codeOf, which already drops 'other' comments. Both tests take 600 ms in timings.json.
- Plain dividers, all class other and deleted by the codemod: waking_attack_fight_test.gd:65, 91 and 107; warden_reactor_test.gd:137 and 297; warning_bound_containment_test.gd:103 and 242. `git grep -c -P '^\s*# --- ' ${T} -- 'sketches/core-loop/tests/*_test.gd'` shows none left in the landed slices, so earlier slices stripped plain dividers too. None of these is a `# --- P-C` or `# --- end` marker.
- Comment readers: `node scripts/sketch-fast.mjs --comment-readers` on the tip scratch printed '4 of 1619' and exited 1. The rows are lore_unlock_test, screens_first_last_test, sitting_played_run_test and w46_hud_findings_test, and none is a slice file.
- BATCH_SOLO words in the slice's 'other' comments (scratch scan with the runner's own regex): 0 hits.
- Path names in comments (res://, .json, .glb, .tres, .tscn): 11 lines in warden_bodies, warden_mind_asset, warden_reactor_asset, warden_swarm_asset, water_flow and wayfinding_rows. `--comment-readers` reads all six as 'same', so the code names them too.
- Quirk candidates: `node scripts/strip-comments.mjs --candidates` over the 48 files gave 45 lines in 11 files, mostly the project's own 'driver' (Warden mount driver) and 'stepped headless' fight. A wider whole-word grep for engine and hardware words added waking_bot_fight:45-46, warden_guard_posture:137, warden_mind:150-151, warden_mind_asset:60, warden_swarm:29-30 and 39, warning_bound_containment:282-284, water_flow:12-14 and 152-153, and wide_picture:11. Only warden_reactor_asset_test.gd:57-58 describes outside engine behaviour that the code beside it works around.
- Existing tags: `git grep -n -P '# quirk:.*(ResourceLoader|import|\.import|imported)' ${T} -- sketches/core-loop` gave 19 lines, none about ResourceLoader.exists and the import cache. `git grep -n -P 'ResourceLoader\.exists\(\) alone|imported cache' ${T}` found only warden_reactor_asset_test.gd:57-58.
- Code readers: `git grep -n -P 'res://tests/w[ahi][a-z0-9_]*_test\.gd' ${T} -- sketches/core-loop` gave 6 lines. Five are tests/unit/bmb_seams_case.gd:53-57 (WARDEN_ALLOWED names warden_bodies, warden_mantle_surface, warden_posture, warden_reactor and windup_rows with exact capture lists), and one is waking_bot_fight_test.gd:48 starting itself as a child. I ran WARDEN_REACH through perl over all 48 files at base and after the simulated strip, and the captures were identical (e.g. windup_rows charging charge_time charging charging): the pattern skips whole-line comments and the slice has no trailing ones.
- Script mentions: `git grep -n -P '(?<![a-z0-9_])w[ahi][a-z0-9_]*_test(\.gd)?\b' ${T} -- scripts .github tools tests sketches/core-loop/tools sketches/core-loop/tests/support sketches/core-loop/tests/unit sketches/core-loop/tests/doubles`. Hits: sketch-fast.timings.json (46 path-keyed rows); sketch-lint.baseline.json:248 (wall_grip, count 4) and :431 (why_callout); sketch-lint.mjs:851 and 855 (exemption 'why' strings for warning_bound tests, code hooks); sketch-fast.test.mjs:864 (a synthetic row named warden_counter_pulse_test); and bmb_seams_case. None reads comment text.
- Line-number cites: `git grep -n -o -P '(?<![a-z0-9_])w[ahi][a-z0-9_]*_test\.gd(:|#L| line | lines )[\d,\-–]+' ${T} -- . ':!scripts/sketch-lint.test.mjs'` gave 1 hit: docs/decisions.tsv:454 `warden_anchor_test.gd:186`, a dated 2026-10-10 log row. Leave it.
- Prose mentions: `git grep -c -P '(?<![a-z0-9_])w[ahi][a-z0-9_]*_test\b' ${T} -- '*.md' '*.tsv' '*.json'` gave 29 files. I printed each live-page hit with 90 characters of context. All of them name a test file or a check label and none cites a comment: sound-coverage.md:66, W1-139.md:23, W1-140.md:11, ART-MISTAKES.md:47, AUDIO-V3.md:46, the park stage pages 1-6, LANDMARK-CARDS.md:222 and 232 (`_tilt()` is a function), wardens/mind.md, reactor.md and swarm.md, PARK.md:604 and ROADMAP.md:65. DEVICES.md, CONTRIBUTING.md, GATE.md, ORCHESTRATOR.md and AGENTS.md name no slice test.
- KNOWN-FAILING.tsv: 1 slice row, `warden_mind_test flake [under_island: the ball latches a knuckle]`. That label is code, at `t.check("under_island: the ball latches a knuckle"` (line 324 at base, 290 after the strip), so it survives. tests/QUARANTINE.tsv: no slice row.
- code_citations_case.gd (D19's file): its CITING list is the six park stage pages and the seven park JSON files, which name slice tests only by file name, with no line cite.
- Simulation in a scratch git repo of the tip (`git init` over the archive). Commit 1 (the tag): `git diff --shortstat` 1 file, 1 insertion, 2 deletions; the dry-run then gives 802 in 47. Commit 2 (codemod): it deleted 802 in 47 files with 0 refused, and printed 47 files, 0 insertions, 848 deletions. The other 46 lines are blank lines the codemod folds. Branch vs base: 47 files, 1 insertion, 850 deletions. `node scripts/token-diff.mjs --base HEAD~2` printed `token-diff: identical`. A second dry-run deleted 0. The judge after the strip reads quirk 1, machine 3 and other 0.
- sketch-lint on the simulated head: pass, 0 findings, L15=124, L16=112, L19=49 (full line: L1=15 L2=0 L3=2 L4=1 L11=53 L14=127 ... L27=9). `--write-baseline` left scripts/sketch-lint.baseline.json unchanged.
- `node scripts/sketch-fast.mjs --base HEAD~2 --dry-run` on the simulated head: 47 changed paths, 11 tests selected (0 solo), about 5 s at width 16. They are the 8 'always (content pins)' tests (every_script_compiles, unit_suite, test_tool_owners, asset_registry, identity_value_lint, colour_meanings, new_world_cost, app_shell) and 3 canaries (enemy_catch_trap_asset, codex_coverage, presentation_random_lint). It lists '47 changed tests run as on the base (same code and smoke header)', and no reader test is picked.
- Overlap: `git ls-tree -r ${T} | grep -i kinetic` showed G62's files are tools/kinetic_sheet_capture.gd and tests/kinetic_sheet_capture_test.gd. G61's files are tree_bot_test, tree_bot_later_seeds_test and scripts/sketch-nightly.mjs. T44 (sa-so), T45 (sp-sz), T47 (we, wo), T48 and T49 (park_*) use disjoint prefixes. T40 (l, m), D18 and D19 own no slice file.

**Parts.**
- **Commit 1: one quirk tag (no code token changes).** Use the file edit tool. In sketches/core-loop/tests/warden_reactor_asset_test.gd, inside `func _run()`, directly above `if not FileAccess.file_exists(GLB) or not ResourceLoader.exists(GLB):`, the two lines (57-58 at the tip, one tab each):
`	# ResourceLoader.exists() alone still answers true from the .import file and the`
`	# .godot/imported cache after the source is deleted; the source file must exist.`
become one line, keeping the one tab:
`	# quirk: Godot's ResourceLoader.exists() still answers true from the import cache after the source GLB is deleted.`
It must be one whole line starting `# quirk: ` and ending in '.'. This is engine behaviour outside the project, and the `FileAccess.file_exists(GLB)` half of the condition works around it. Without the note, the first half reads as redundant and a later cleanup could delete it. Expect `git diff --shortstat` to show 1 file, 1 insertion, 2 deletions. Tag nothing else (see leave).
- **Commit 2: run the codemod over the slice.** From the repository root, first confirm the globs match 48 files: `ls sketches/core-loop/tests/wa*_test.gd sketches/core-loop/tests/wh*_test.gd sketches/core-loop/tests/wi*_test.gd`. Then run `node scripts/strip-comments.mjs` with the same three globs as separate arguments. Expect 802 deletions in 47 files, 0 refused (804 less the 2 lines the tag replaced), and `git diff --shortstat HEAD~1` of 47 files, 0 insertions, 848 deletions. The branch against its base is 47 files, 1 insertion, 850 deletions. A second `--dry-run` must delete 0 in every file. The codemod deletes these comments, which no tool reads:
- the two smoke-looking lines below line 5, warden_driver_ahead_test.gd:10 `# smoke: timeout=60s` and warden_ratchet_test.gd:171 `# smoke: solo timeout=60s`;
- the seven plain `# --- ` dividers (waking_attack_fight 65, 91, 107; warden_reactor 137, 297; warning_bound_containment 103, 242).
Keep the three `# smoke:` headers at line 1 of waking_attack_fight_test, waking_bot_fight_test and warden_counter_pulse_test byte for byte; the codemod keeps them. After the commit, a scratch script under artifacts/local/ that imports readComments must count quirk 1 and machine 3 over the 48 files, and nothing else.

**Left, with reasons.**
- Every other quirk candidate is stripped, not tagged, because each describes the project's own rule, history or an evidence limit:
- warden_driver_ahead_test 7-9: worker-thread load history (cloud, 13 Nov).
- waking_bot_fight_test 45-46: why the runs use a fixed-90-fps child, which is the project's runner choice.
- warden_guard_posture_test 137: the project's rigid_ball.recent_velocities buffer.
- warden_mind_test 150-151 and warden_reactor_test 450: the posture rule counts one contact gain per frame.
- warden_swarm_test 29-30 and 39: the project's float clocks and hit-stop.
- warden_reactor_test 67: the project's hit stop.
- warden_mind_asset_test 60: AnimationPlayer needs the tree, a documented engine rule.
- warning_bound_containment_test 282-284: generic float precision against the project's own TOLERANCE.
- water_flow_test 12-14 (dummy renderer, an evidence limit) and 152-153 (GPU history).
- wide_picture_test 11: test design.
- warning_distance_test 10-12, 71 and 91: the project's own autocorrelation method.
- Do not move the two below-line-5 smoke lines into the header. Moving `# smoke: solo timeout=60s` would change how warden_ratchet_test runs (it would turn solo), which is a behaviour change. timeout=60s cannot lower the 180 s floor anyway, and both tests run in 600 ms.
- docs/decisions.tsv:454 (`warden_anchor_test.gd:186`) is a dated log row. Leave it.
- Live pages that name slice tests by file name or check label only: the park stage pages, LANDMARK-CARDS.md, wardens/*.md, AUDIO-V3.md, PARK.md, ROADMAP.md, ART-MISTAKES.md, W1-139/140.md and sound-coverage.md. Edit no Markdown.
- Leave scripts/sketch-fast.timings.json, scripts/sketch-lint.baseline.json (path-keyed, unchanged by --write-baseline), sketch-lint.mjs's exemption rows and bmb_seams_case.gd's WARDEN_ALLOWED: the captures are unchanged after the strip.
- wav_io_test.gd has nothing to delete.
- The w1*, w4*, w5* tests (37 files) belong to no round-65 candidate; a later slice takes them. we* and wo* are T47's. w46_hud_findings_test's `--comment-readers` row is in the w4 slice, not this one.
- Leave sketch-fast.test.mjs's `--comment-readers` CLI test: rows remain after this slice and the command still exits 1.
- The pool.tsv and units.tsv updates for LEAD-170 are the Gate's after the merge.

**Done looks like.** - The 47 changed files hold no comment except the three line-1 `# smoke:` headers (byte for byte) and the one `# quirk:` line in warden_reactor_asset_test.gd.
- The codemod deleted 802 lines in 47 files with 0 refused, and a dry-run over the three globs now deletes 0.
- The branch against its base shows 47 files, 1 insertion, 850 deletions.
- `npm run check:token-diff -- --base <base>` prints identical.
- The judge counts quirk 1 and machine 3 over the 48 files.
- `--comment-readers` still exits 1 with no slice row: 4 of 1619 at dbd9b0ace, fewer once T40 or T44 land.
- `npm run sketch:lint` passes with L15=124, L16=112 and L19=49 unchanged, and `--write-baseline` leaves no diff.
- The plain sketch:fast picks 11 tests (8 always, 3 canaries) and lists 47 changed tests as running as on the base.
- The extra --base-check call passes.
- No Markdown changes and no comment is added.
- CI is green on a draft PR against entropy/gate titled 'T46: the top-level tests starting with wa, wh or wi lose their explanatory comments', which gives the deletion count, the one tag and the token-diff result.

**Focused tests.**
- ls sketches/core-loop/tests/wa*_test.gd sketches/core-loop/tests/wh*_test.gd sketches/core-loop/tests/wi*_test.gd (48 files)
- node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/wa*_test.gd sketches/core-loop/tests/wh*_test.gd sketches/core-loop/tests/wi*_test.gd (base: 804 in 47 of 48 files, 0 refused; after commit 1: 802; head: 0 in every file)
- npm run check:token-diff -- --base origin/entropy/gate (exit 0, identical)
- node scripts/sketch-fast.mjs --comment-readers (no wa/wh/wi row; 4 of 1619 at dbd9b0ace; exit 1)
- node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate (plain; 11 tests, about 5 s of test time; unit_suite_test covers bmb_seams_case WARDEN_ALLOWED, combat_helper_owners_case, mesh_fx_owners_case and code_citations_case)
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate --base-check --test warden_reactor_asset_test --test warden_driver_ahead_test --test warden_ratchet_test (the tagged file and both files whose below-header smoke lines go; about 2 s; the plain call skips all three as running as on the base. Start it from the same script file as the plain call.)
- npm run sketch:lint (pass; L15=124, L16=112, L19=49; `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline` leaves no diff)

**Risks.**
- The tag is a judgement call. I read the behaviour (ResourceLoader.exists answers from the .import remap after the source is deleted) from the existing comment and the code's FileAccess guard; I did not run Godot to confirm it. If the Gate rules it a documented engine rule, strip it: the codemod count becomes 804, commit 1 disappears, and the judge reads quirk 0.
- The tag must end in '.' and be a single whole line with one tab. Otherwise the judge treats the next comment as a quirk continuation.
- The three globs depend on today's file names. If T47 or another unit adds a wa/wh/wi test first, recount with `ls` before running the codemod.
- Not one changed test runs in the plain call, because all 47 'run as on the base'. Token-diff identity is the proof for the 44 files the extra call does not run. The large ones (warden_anchor 100 s, warden_swarm 112 s, waking_bot_fight 171 s solo) stay out on purpose.
- bmb_seams_case's WARDEN_ALLOWED holds exact capture lists for five slice files. I checked the captures unchanged with perl, which supports \G; unit_suite_test in the plain call is the Godot proof.

**Not settled.**
- I did not run Godot. Token-diff identity, the unchanged lint and the 11-test pick rest on Node runs over a scratch git copy of dbd9b0ace. The scratch copy came from `git archive`, and `git add -A` in it skipped 29 gitignored paths, none under sketches/core-loop/tests.
- Whether the Gate accepts the one ResourceLoader tag (see risks).
- Overlap with the other round-65 candidates and in-flight units: there is no file overlap with T44, T45, T47, T48, T49, G61, G62, T40, D18 or D19, so any landing order works. Only the `--comment-readers` row count in the receipt depends on what lands first (T40 clears lore_unlock; T44 may clear screens_first_last and sitting_played_run). The slice is small enough that the Gate could fold it into T47 as one wa-wo unit, but as scoped it stands alone.
- I checked prose cites by line-number forms and by printing every live-page mention with context. A page that paraphrases one of these comments without naming the test could have slipped through.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- No missed caller or pin breaks the plan. The scope's code-reader search covered only the six `res://tests/w[ahi]...` path hits. The Godot scanners that read every file under res://tests are: tests/unit/bmb_seams_case.gd:184 (WARDEN_REACH, exact capture lists), :231 (BALL_REACH/PROBE_REACH), :289 and :296 (must be empty); tests/unit/code_citations_case.gd (ROOTS, symbol lookup only, and it already refuses a name found only in a comment); tests/unit/combat_helper_owners_case.gd:18 SCAN_ROOTS (must find nothing); tests/unit/mesh_fx_owners_case.gd:42 (`everything` must hold no OUTSIDE_REACH name); tests/unit/world_reach_ins_case.gd:93 (a `var threaded_in_bot_runs` declaration pattern); test_tool_owners_test.gd:10 ROOTS; and every_script_compiles_test. I found them with `git grep -l -P 'SourceScan\.|source_scan\.gd'`, which gave 79 files that also name res://tests, filtered to the lines that pass res://tests as a scan root. source_scan.gd reads raw text and strips no comment, so the scope should name them. Removing comments can only make a must-be-empty check stronger. WARDEN_ALLOWED skips whole-line comments, and the scope checked it with perl. All of these run in unit_suite_test or are 'always' tests in the plain call, so the plain sketch:fast is the Godot proof for them.
- All 850 deleted lines are whole-line comments or blank lines. I diffed the base against the stripped copy, and no deleted line is anything else. way_out_paint_test.gd:150 builds a `source_code` triple-quoted string with no `#` in it, and the codemod leaves it untouched.

**Claims in the scope that are wrong.**
- 'The plain sketch:fast picks only 11 tests, about 5 s of test time' is loose wording. The dry-run prints 'about 5s at width 16'. Its own per-test rows add up to about 84 s, and every_script_compiles alone is 48.4 s. The count of 11 (8 always and 3 canaries, 0 solo) is correct.
- No claim in the scope is wrong in substance. I re-ran it on a full scratch git copy of dbd9b0ace and every figure matched:
- 48 files match the globs.
- The dry-run gives 804 deletions in 47 files, with 0 refused.
- The tag commit is 1 file, 1 insertion, 2 deletions.
- The codemod commit deletes 802 lines, and --shortstat shows 47 files, 848 deletions.
- The branch against its base shows 47 files, 1 insertion, 850 deletions.
- `token-diff --base HEAD~2` prints identical.
- The judge after the strip counts machine 3 and quirk 1. The tag lands at line 47.
- `--comment-readers` shows 4 of 1619 rows (lore_unlock, screens_first_last, sitting_played_run, w46_hud_findings), all 48 slice tests are 'same', and it exits 1.
- sketch-lint passes with identical baseline entries on base and head (L15=124, L16=112, L19=49), and `--write-baseline` leaves no diff.
- The sketch-fast dry-run picks 11 tests and lists 47 tests as running as on the base.
- check-docs passes on the head: 0 failures, 0 known-failing findings.
- 414 Node tests pass on the head: sketch-fast, sketch-lint, godot-test-runner, known-failing, sketch-nightly, strip-comments, comment-lines, ci/selection-mutation, gate and gate/pc.

**Overlap with the unit in flight.**
- None at the file level. T47 (we*, wo*), T44 (sa-so), T45 (sp-sz), T48 and T49 (park_*), G61 (tree_bot_test, tree_bot_later_seeds_test, scripts/sketch-nightly.mjs), G62 (tools/kinetic_sheet_capture.gd and its test), T40 (l and m tests), D18 and D19 own no file of this slice. D19 owns tests/unit/code_citations_case.gd, which scans res://tests, but T46 does not edit it, and its symbol check already ignores comments. Any landing order works. Only the --comment-readers row count in the receipt depends on what lands first.

**The plan the check recommends.** No plan leaves less code. As scoped, the slice is two commits: the one ResourceLoader `# quirk:` tag, then the codemod over the three globs. It deletes every other comment, adds no layer and fits one short session. The tag is consistent with T42's accepted engine-behaviour tags, such as the GLB vertex colours loading linear. It is the only explanation for the otherwise redundant `FileAccess.file_exists(GLB)` half of the guard at warden_reactor_asset_test.gd:59, which no other test repeats. Folding T46 into T47 as one wa-to-wo unit is possible but not needed.

**What the brief must carry.**
- Name the scanners rooted at res://tests, which read raw text through tests/support/source_scan.gd with no comment stripping:
- in tests/unit: bmb_seams_case (WARDEN_REACH and WARDEN_ALLOWED; BALL_REACH and PROBE_REACH at :231; SETTER_WRITE and SYNERGIES_ALIAS), code_citations_case, combat_helper_owners_case, mesh_fx_owners_case and world_reach_ins_case;
- test_tool_owners_test and every_script_compiles_test.
State that the always-run unit_suite_test and the always-run tests in the plain call cover them, so they need no extra --test.
- The scratch judge script must read `readComments(text, '.gd').comments`. readComments returns `{comments, refused}`, not an array, and a writer who iterates the return value directly gets 'rows is not iterable'. The check should also fail when `refused` is set for any of the 48 files.
- The three line-1 `# smoke:` headers keep their parenthesised explanations byte for byte. The judge classes the whole line as machine, as T42 did with its ten headers. Do not trim them.
- The quirk line must be one sentence ending in '.', with exactly one leading tab. The expected text: `\t# quirk: Godot's ResourceLoader.exists() still answers true from the import cache after the source GLB is deleted.` The condition below it is at line 59 at the tip.
- Correct the timing wording: the plain call is 'about 5s at width 16' (wall time at width 16), not 5 s of total test time. every_script_compiles alone is about 48 s.
