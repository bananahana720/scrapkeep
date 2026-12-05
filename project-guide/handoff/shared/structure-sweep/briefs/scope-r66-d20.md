# Scope of unit D20, round 66

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** D20: PILOT-CLIPS names code instead of line numbers in its remaining sections and joins the citation check (LEAD-397)

**Why.** At tip 4e08355ba, `sketches/core-loop/design-v3/PILOT-CLIPS.md` still holds 84 tokens that the case's LINE_CITATION regex matches. There are also two line cites the regex does not read: `compile_check.sh:6` on line 316 and `asset_budgets.json:45-49` on line 510. Most of these cites have drifted, and several now state something false:
- Line 234 says the Rivet/Sable/Kest export has "no `canonical_indices`", but `author()` in anim_pilot_reactions.py now calls it.
- Line 316 gives a hard-coded `/home/andrew/...` Godot default that compile_check.sh no longer has.
- Line 529 says `export_presets.cfg` has an empty include_filter, but all three presets now list `src/presentation/clips/*.json`.
- Line 510 gives a 4,600-tri pilot budget that is now 12,000.
- Line 299 cites a pilot_cannon.py comment that the comment sweep removed (it is still in 18b802bcf).

No test reads the page, so a rename of something it names (for example `_offer_queue`) passes unnoticed. The fix is about 52 in-place line edits plus 2 lines in the citation case. It adds no code and no layer, and one writer can do it in one session.

**Files it would change.**
- sketches/core-loop/design-v3/PILOT-CLIPS.md
- sketches/core-loop/tests/unit/code_citations_case.gd

**Searches it ran.**
- git show 4e08355ba:scripts/ci/dated-records.json -> PILOT-CLIPS.md, ROSTER-LOOK.md and code_citations_case.gd are not frozen and not logs (24 frozen pages, 4 logs); the pilots/*.md sheets are dated specs by STRUCTURE-SWEEP mistake 5
- perl, with the case's LINE_CITATION `[\w/.]*\.(?:gd|py|mjs|gdshader)(?::|#L)\d+|`:\d+|[\w/.-]*\.md(?::|#L)\d+`, over PILOT-CLIPS at the tip -> 84 tokens on 52 lines: 143-148, 216-219, 227, 234-237, 281-293, 297, 299, 344, 356, 373, 381, 390-392, 394, 396, 408, 425, 437, 441, 463, 466, 475, 488, 529. Nothing before line 143. A broader pattern that adds .sh/.json/.cfg finds 86: the extra two are line 316 (tools/coordinator/compile_check.sh:6) and line 510 (assets/asset_budgets.json:45-49)
- D19's grep `\.(gd|py|mjs|gdshader|md|toml|sh|json|cfg)(:|#L)\d+|`:\d+|, :\d+|lines \d+ to \d+` over the page -> 49 lines at the tip, 0 on the scratch draft
- git grep -n -P 'PILOT-CLIPS\.md(:|#L)\d+' 4e08355ba -> 7 hits: 3 in docs/decisions.tsv (a log, cites by section), 2 fixture strings in scripts/sketch-lint.test.mjs (plants, not cites), design-v3/pilots/cannon.md:445 citing PILOT-CLIPS.md:146, and design-v3/pilots/sable.md:304 citing PILOT-CLIPS.md:118-122. Both pilot sheets are dated specs and are not to be edited. Line 146 is already the Tarn row, not the Cannon row on 148, so that cite had drifted before this unit
- git grep -o 'PILOT-CLIPS' over sketches/ and scripts -> 21 files. The others cite by section: 1, 1.1, 1.2, 1.3, 2, 4.2 to 4.4, 5, 6, 7.1, 8 and 10. So every section number must stay
- ls-tree for every cited file -> all exist except tools/asset-forge/kinds/model/brief.shell.md (removed in 3a131e64e). Grip.L/Grip.R now live in `CONTROLS` in tools/blender/shell_base.py, its only .py definition
- perl emulation of _citations()/_missing() (cites.pl in the scratchpad), checked against ROSTER-LOOK's 47 cites noted in commit bf4fa535c -> tip pages hold 297 symbol cites (ROSTER-LOOK 47; stage pages 45, 47, 50, 44, 21, 25; park json 5, 6, 5, 2), 0 missing. PILOT-CLIPS at the tip: 76 cites, 0 missing. Scratch draft with every rewrite below: 0 line tokens, 87 cites, 0 missing, still 554 lines, and lines 1-148 unchanged in count
- git log -G'MIN_CITATIONS :=' on the case -> 81, then 160 (against 173), then 230 (against 247). The ratio is about 0.93 of the count found
- git grep for _offer_queue -> 0 CITING pages, 1 code file, 2 sites. `arg_matches`: 0 pages, 2 files, 2 sites. So renaming `_offer_queue` in hero_assets.gd stays green on the base and fails after the unit
- git show pool.tsv row LEAD-396 (D21) -> it also adds MOTION-SPEC to `CITING` and raises `MIN_CITATIONS` in tests/unit/code_citations_case.gd: a file-level overlap with D20
- Declaration-only `_missing()` measured: 22 of the 224 distinct cites on all CITING pages plus the draft name a dictionary key or enum member with no func/const/var/signal/enum/class declaration, for example map_spillway.gd basin and map_dig.gd vault. Tightening the rule would break them
- git grep 'clips/pending' -> only PILOT-CLIPS line 275 mentions it; the folder does not exist, and sable.json and cannon.json sit in src/presentation/clips/ as partial tables that list only idle_loop
- export_presets.cfg include_filter -> lines 9, 28 and 47 all list src/presentation/clips/*.json

**Parts.**
- **Commit 1a: PILOT-CLIPS.md, line tokens to names (sections 1.2, 4, 5, 6, 7, 8, 9, 10).** Edit every line in place. Add or remove no line, and above all keep lines 1-148 at their numbers, because sable.md:304 cites 118-122 and cannon.md:445 cites 146. Keep every section number and row label, and add no `|` inside a table cell. Find each line by its text. Mapping, read from the code at the tip:
- 143: `NOTES` and `pose()` in `tools/blender/anim_pilot_reactions.py` (the wrench note, the ear and tail rotations).
- 144, 145, 146: `design-v3/pilots/{rivet,kest,tarn}.md` section 6. Kest also gets `check()` in `anim_pilot_drop.py` (the preen check).
- 147: the docstring and `verify_motion()` of `pilot_tally.py`.
- 148: `pose()`, `check()` and `OBSERVATIONS` in `pilot_cannon.py`.
- 216: `author_table()` in anim_pilot_drop.py; `pose()`, `KEYS` and `author()` in anim_pilot_reactions.py.
- 217: `REST` and `POSES`, `lerp_pose()` and `animate_and_export()` in anim_tarn.py.
- 218: `pose()`, `animate()` and `verify_motion()` in pilot_tally.py.
- 219: `pose()`, `actions()` and `check()` in pilot_cannon.py.
- 227: `author()` in anim_pilot_reactions.py (the brace/heave brief source), and the docstring of anim_tarn.py.
- 234-237, base-scene column: `author()` in anim_pilot_reactions.py, `animate_and_export()` in anim_tarn.py, `main()` in pilot_tarn.py, `PREVIEW` and `main()` in pilot_tally.py, `main()` in pilot_cannon.py.
- 234-237, exporter-arguments column: each pilot's row of `EXPORT_ROUTES` in `pilot_clips.py`, which step 4 already says it reuses. Drop the false "no `canonical_indices`": `export()` there runs it on a baked (polished) mesh.
- 281, 282, 286, 288, 290: `pose()` in anim_tarn.py.
- 284, 289: `pose()` in anim_pilot_reactions.py.
- 285: `body()` in anim_pilot_drop.py.
- 287: `solve_tally_arm()` in `pilot_tally.py`, with the line range dropped.
- 291: `sable_pose()` in anim_pilot_drop.py.
- 292: `PILOTS.md` section 4, "Rig".
- 293: `NOTES` in anim_pilot_reactions.py.
- 297: `GRIPS` in anim_tarn.py.
- 299: the pilot_cannon.py:323 'reason' comment is gone, so cite `actions()` in pilot_cannon.py and `animate()` in pilot_tally.py, and give the receipt as `author()` in anim_pilot_reactions.py.
- 316: `tools/coordinator/compile_check.sh` reads `GODOT`, else asks `scripts/godot-home.mjs --bin`. Remove the dead /home/andrew default.
- 344: `PILOTS.md` section 2.
- 356: `CONTROLS` in `tools/blender/shell_base.py`.
- 373: `main()` in verify_pilot_drop.py.
- 381: `check_assets()` in `pilot_reactions_test.gd`.
- 390: `animate_and_export()` in anim_tarn.py.
- 391: `check()` in anim_pilot_drop.py, `animate_and_export()` in anim_tarn.py, `verify_motion()` in pilot_tally.py, `check()` in pilot_cannon.py.
- 392: `verify_motion()` in pilot_tally.py.
- 394: `check()` in pilot_cannon.py.
- 396: `check()` in anim_pilot_drop.py and `verify_motion()` in pilot_tally.py.
- 408: drop `:1`.
- 425: drop `:3-6`.
- 437: `_run()` in `pilot_reactions_slam_test.gd`.
- 441: the `run_policy()` pattern in `pilot_reactions_test.gd`.
- 463: `:47` and `:52` become the clip count and the loop check in `check_assets()`; `:131` becomes `run_policy()`, both in `pilot_reactions_test.gd`.
- 466: `run_policy()` in `pilot_reactions_test.gd`.
- 475: `_rig()` in `pilot_tarn_asset_test.gd`, `_pilot()` in `pilot_tally_asset_test.gd`, and `CLIPS` and `check_rig()` in `pilot_cannon_asset_test.gd`.
- 488: `check_assets()` in `pilot_reactions_test.gd`.
- 510: 12,000 tris, 8,100 verts, 5 draws, citing the `pilot` class in `assets/asset_budgets.json` (4,600 and 3,100 before the 18 October 2026 model polish).
- 529: every preset's `include_filter` in `export_presets.cfg` now lists `src/presentation/clips/*.json`.
The scratch draft at /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/d20/draft.pl holds every old/new pair. On the scratch copy it gives 0 tokens, 87 cites and 0 missing.
- **Commit 1b (same commit): the prose fixes from LEAD-397.** Four fixes, each in place on its own line:
1. Line 47: `check_assets()` in `pilot_reactions_test.gd` requires the seven kept clips plus every new clip the pilot's pose table lists (`required_for()` in `pilot_clip_trigger.gd`). That is all eleven for Rivet, Kest and Tally, and only `idle_loop` for Sable, Tarn and the Cannon, whose tables set `"partial": true`. The rest of the sentence stays: loops only under `_loop`, bone tracks only, and `RESET` skipped.
2. Line 45: retitle it, for example "**One route for new clips.**": `tools/blender/pilot_clips.py` builds every new clip from the pilot's pose table (section 4.2), while the seven kept clips stay on the four older routes that section 4.1 lists. Keep the second sentence about the shared scripts.
3. Line 39: "With neither clip it warns once" becomes "With no usable base clip it warns once". This matches `_to_base()` in hero_assets.gd: while riding it falls back from `BASES.flight` to `BASES.idle`, and it warns only when the clip it lands on is missing.
4. Recommended, though not in the row: line 275 still sends Sable's and the Cannon's tables to `src/presentation/clips/pending/`, a folder that no longer exists. Replace it with 'Tarn's, Sable's and the Cannon's tables are partial and list only `idle_loop`', and write `tests/support/pilot_clip_trigger.gd required_for` as `required_for()` in `pilot_clip_trigger.gd`, so the case checks it. If the writer skips this, it stays an open fact on a live page.
- **Commit 2: code_citations_case.gd joins PILOT-CLIPS.** Add "res://design-v3/PILOT-CLIPS.md" to `CITING`, sorted before "res://design-v3/ROSTER-LOOK.md". Raise `MIN_CITATIONS` from 230 to floor(0.93 × the count the probe prints on the head), matching the D7/D8 ratio. With the draft the count is 297 + 87 = 384, so 357. Leave `HISTORY` and the plants as they are; PILOT-CLIPS adds no history token. Pin it with D19's method: an uncommitted `-s` probe under artifacts/local that preloads tests/support/t.gd and the case. Before the unit, (a) adding PILOT-CLIPS to CITING fails on 84 line tokens, and (b) with CITING unchanged, renaming both `_offer_queue` sites in src/presentation/hero_assets.gd stays green. After the unit the same rename fails with an exact list of two entries: `PILOT-CLIPS.md: hero_assets.gd _offer_queue (no such symbol)`. Revert both. Commit order 1, then 2 keeps every commit green.

**Left, with reasons.**
- The `_missing()` weakness (a name counts on any code line, so a common name like `paint` or `react` survives a rename). The cheapest fix, a declaration-only rule, refuses 22 of the 224 distinct cites that resolve today, because they name dictionary keys or enum members (map_spillway.gd basin, map_dig.gd vault and others). Fixing it needs a new key shape and new plants: a code unit in its own right, not part of a doc unit. File it as its own lead.
- ROSTER-LOOK's `asset_budgets.json:45` (line 297) and `:75` (line 287). The case's regex does not read .json, and on line 297 the cite carries a sum: 4,600 + 6,600 + 4,800 = the 16,000-tri pod ceiling. With the pilot class now at 12,000, that sum is a design question, not a pointer to rename. Make it a new lead so the PILOT-CLIPS unit stays one page.
- Line 481 `--max-tris 4600`, in section 8's PE unit VERIFY. It is the wave P-E plan's own acceptance value, contains no line token, and no checker reads it. Rewriting it would rewrite a past wave's brief.
- pilots/sable.md:304 and pilots/cannon.md:445, which cite PILOT-CLIPS by line. They are dated wave-13 specs (mistake 5), so they are not edited. D20 keeps lines 1-148 at their numbers so neither cite moves further.
- docs/decisions.tsv, a log, which cites PILOT-CLIPS by section only.

**Done looks like.** Done means all of the following hold:
- The case's LINE_CITATION regex and D19's broader grep (`\.(gd|py|mjs|gdshader|md|toml|sh|json|cfg)(:|#L)\d+|`:\d+|, :\d+|lines \d+ to \d+`) both print nothing for PILOT-CLIPS.md.
- `git grep -n -w _seat_pilot -- sketches/core-loop/design-v3/PILOT-CLIPS.md` prints only the section 8 PE-0 SCOPE line.
- The page keeps 554 lines (or at least lines 1-148 unmoved), and every `## ` and `### ` heading number is unchanged.
- The three LEAD-397 prose notes are fixed (line 275 also, if taken).
- PILOT-CLIPS is in `CITING`, `MIN_CITATIONS` is floor(0.93 × found) for the found count stated in the PR, and `unit_suite_test` passes.
- The probe shows the `_offer_queue` rename green on the base and red after the unit.
- No comment is added.
- `npm run sketch:fast -- --base <tip>` (plain), `npm run sketch:lint`, `npm test`, `npm run lint:js`, `npm run check:docs` and `npm run check:project` all pass.
- The pull request text lists each replaced token with its new name.

**Focused tests.**
- sketches/core-loop/tests/unit_suite_test.gd (runs tests/unit/code_citations_case.gd; in ALWAYS in scripts/sketch-fast.mjs, so the plain call picks it)
- scratch -s probe of code_citations_case.gd: _line_tokens, _citations and _missing over PILOT-CLIPS, plus the _offer_queue rename pin
- npm run check:docs and npm run check:project (Markdown changed)
- node scripts/dated-records.mjs (pre-push; neither file is frozen)

**Risks.**
- Merge-conflict risk with D21: LEAD-396 also adds MOTION-SPEC to `CITING` and raises `MIN_CITATIONS` in the same case file. The MIN_CITATIONS line conflicts outright, and the floor must be recomputed over both pages. Land D20 first. In round 66, D21 should leave code_citations_case.gd alone and add MOTION-SPEC in the next round, or the Gate recomputes MIN when it stacks. D21 should also keep CUSTOMIZE.md section 6, which PILOT-CLIPS line 334 cites. Separately, MOTION-SPEC lives in docs/art/reference/, outside res://, so the case's `SourceScan.text("res://...")` may not reach it at all; that is D21's problem to settle.
- A shape trap from D19: a lone backticked word right before a "`a`, `b` in `x.gd`" list gets read into the list. In the draft the new .gd cites (`check_assets()`, `run_policy()`, `_rig()`, `_pilot()`, `CLIPS`, `check_rig()`, `_run()`, `required_for()`) all resolve with 0 missing. The writer must rerun the probe after every edit, because a reworded sentence can change what parses.
- The .py cites in "`name()` in `file.py`" form are not checked by the case, whose SHAPES read only .gd. They can drift again unseen. That is accepted: widening SHAPES and ROOTS to .py is a code change outside a doc unit.
- Line-number coupling: any added or removed line above 148 moves the targets of the dated pilot-sheet cites. Every edit must be in place.
- `_run` (pilot_reactions_slam_test.gd) and `react` are generic names that `_missing()` will keep matching after a rename (the weakness left above). Any more specific name the writer finds at the cited lines would be better.

**Not settled.**
- The exact `MIN_CITATIONS`: the perl emulation gives 384 found (so 357), but it read 250 on the park pages where commit 679244a09 recorded 247. The writer takes the count from the Godot probe on its head.
- Whether the four-column exporter table at lines 234-237 should name `EXPORT_ROUTES` in pilot_clips.py (proposed) or the old routes' own export functions (`author()`, `animate_and_export()`, `export_pilot()`, `export()`). Both remove the tokens. EXPORT_ROUTES is what step 4 says the build uses today.
- Whether to take the optional line 275 fix. It is recommended because the `pending/` folder does not exist, but LEAD-397 does not name it.
- I did not run Godot. Every count comes from a perl emulation of the case's regexes over a git-archive scratch copy (src, tools and tests at the tip), checked against ROSTER-LOOK's known 47.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- None that break a test. I re-ran the searches at tip 4e08355ba: `git grep -n -P 'PILOT-CLIPS\.md(:|#L)\d+'` gave 7 hits, the same set the scout found (3 in docs/decisions.tsv, 2 fixtures in scripts/sketch-lint.test.mjs, cannon.md:445, sable.md:304). `git grep -c PILOT-CLIPS` outside design-v3 found 13 files. Every one cites by section or by bare filename: rivet.json "sections 1.1 and 1.3", roster.json "sections 1.1, 1.2 and 2", tally.json "sheet": "design-v3/PILOT-CLIPS.md" with row "1.1 ...", pilot_clips.py "4.2 to 4.4", render_pilot_clips.py "7.1", verify_pilot_clips.py "6" and "8", shell_cannon.py. No test reads the page. `git grep code_citations|MIN_CITATIONS` finds only the case and records, so no node test or other test pins `CITING` or the MIN value.
- A dependency the scout did not name: the page already cites `world_one_shell_{rivet,sable,kest}_test.gd` `_check_rig()` on line 47. Those files belong to the in-flight T47 (the "wo" tests). Once D20 lands, a rename of `_check_rig` in those files fails unit_suite_test. I archived the T47, T49 and G61 branches and ran my emulation of the case over the draft and the current CITING pages on each: 87 cites with 0 missing, and 297 with 0 missing. So nothing breaks today, but D20 should be based on the tip after T47 and T49 land, and the probe rerun there.

**Claims in the scope that are wrong.**
- "84 tokens on 52 lines" is wrong. The case's LINE_CITATION finds 84 tokens on 47 lines. Line 283 has none, though the scout's range 281-293 includes it. The 49 lines from D19's broader grep are those 47 plus lines 316 and 510. The token count and the plan are unaffected.
- Risk note on D21: PILOT-CLIPS line 334 does cite `CUSTOMIZE.md` section 6. That is correct, but it only matters if D21 renumbers CUSTOMIZE's sections. The LEAD-396 row asks D21 for line-cite fixes, so this is a note for D21, not a constraint on D20.
- Draft line 529 (section 10 risk row): the rewrite now reads 'A pose table under `src/` might not ship in the exported build (every preset's `include_filter` ... now lists `src/presentation/clips/*.json`)'. The row contradicts itself: it states a risk and, in the same breath, says the risk is gone. It is not a false pointer, but it should say the risk is closed, for example 'Closed: every preset's include_filter lists ...', without adding a `|`.
- Draft line 216 (section 4.1 Rivet/Sable/Kest row) reads 'per-pilot branches in `pose()` (`pose()` in `anim_pilot_reactions.py`)'. The doubled name is clumsy. Write 'per-pilot branches in `pose()` in `anim_pilot_reactions.py`' instead. This is a nit and changes no count that matters, because .py names are not parsed.

**Overlap with the unit in flight.**
- D21 (round-66 candidate, LEAD-396) also adds a page to `CITING` and raises `MIN_CITATIONS` in sketches/core-loop/tests/unit/code_citations_case.gd. That is a file-level overlap on line 36. Land D20 first. In round 66, D21 should leave the case alone, or the Gate recomputes MIN when it stacks the second one. MOTION-SPEC is at docs/art/reference/, outside res://, so `SourceScan.text("res://...")` cannot reach it as written.
- No file-level overlap with T47, T49 or G61, or with T50, T51, T52, G63, G64 or C31. None of them touches PILOT-CLIPS.md or code_citations_case.gd. The draft cites names in hero_assets.gd, pilot_reactions.gd, rescue_site.gd, player_ball.gd, class_preview.gd, set_dressing.gd, run_state.gd, ability_state.gd, cannon_kit.gd, pilot_clip_trigger.gd, pilot_reactions_test.gd, pilot_reactions_slam_test.gd and pilot_{tarn,tally,cannon}_asset_test.gd. No candidate touches any of those files. Line 47's existing cites into world_one_shell_*_test.gd depend on T47 (see missed_callers): it is a pin, not a write conflict, and the T47 branch keeps `_check_rig`.

**The plan the check recommends.** The plan is already minimal: in-place edits to one page, and 2 lines in the case. No smaller plan removes the 84 tokens and puts a test on the page. Keep it, with two small changes. (1) Reword the line 529 risk row as closed, not as a live risk that contradicts its own parenthesis. (2) Take the line 275 fix. `src/presentation/clips/pending/` does not exist, and sable.json, tarn.json and cannon.json at the tip are `\"partial\": true` with clips == ['idle_loop'] (I checked them with python -I). Rewriting `tests/support/pilot_clip_trigger.gd required_for` as `required_for()` in `pilot_clip_trigger.gd` also brings it under the check.

**What the brief must carry.**
- Base: the integration tip after T47 (we/wo tests) and T49 (park_r to park_z tests) have landed, not 4e08355ba. PILOT-CLIPS line 47 already cites `_check_rig()` in world_one_shell_{rivet,sable,kest}_test.gd, which T47 is editing. Rerun the citation probe on the actual base before taking the MIN count.
- Take MIN_CITATIONS from the Godot `-s` probe on the head, not from the perl emulation. My independent emulation agrees with the scout's: 76 cites on the page at the tip, 87 on the draft, 297 on the current CITING pages, 0 missing. The scout says the emulation read 250 on the park pages where commit 679244a09 recorded 247. So the floor is floor(0.93 × the probe count), and the PR states that count.
- Line 529: say the export risk is closed, for example 'Closed (every preset's `include_filter` in `export_presets.cfg` lists `src/presentation/clips/*.json`): a pose table under `src/` ships in the exported build ...'. Do not keep the risk wording with a contradicting parenthesis. Add no `|`.
- Line 216: write 'per-pilot branches in `pose()` in `anim_pilot_reactions.py`' without the doubled name.
- Lines 234-237, exporter column: keep the `EXPORT_ROUTES` rows. pilot_clips.py at the tip reads `'rivet': ({}, False), 'sable': ({}, False), 'kest': ({}, False), 'tarn': ({'export_vertex_color': 'ACTIVE'}, True), 'tally': ({'export_vertex_color': 'ACTIVE', 'export_extras': False}, True), 'cannon': ({}, True)`, and `export()` runs `canonical_indices` when `canonical or polished`. If the Rivet/Sable/Kest cell mentions canonical indices at all, it should say 'only on a polished mesh', not 'no `canonical_indices`'.
- Line 316: `compile_check.sh` at the tip is `godot="${GODOT:-$(node "$repo/scripts/godot-home.mjs" --bin 2>/dev/null)}"`, so the draft wording is right. Name `scripts/godot-home.mjs` as a path from the repository root, because the page is under sketches/core-loop, where `tools/...` paths are sketch-relative.
- Line 510: the `pilot` class in asset_budgets.json is tris 12000, verts 8100, draws 5, and its set_by is '2026-10-18 model polish ... tris 4600 to 12000 and verts 3100 to 8100'. The draft's date and old values match. Leave line 481's `--max-tris 4600` as the past wave's acceptance value.
- Do not touch docs/decisions.tsv, pilots/sable.md, pilots/cannon.md or structure-sweep/docs.md (which lists the page as 555 lines; that is a coordinator record). Keep lines 1-148 at their numbers and keep every `##`/`###` heading. The draft passes both: heading lines match exactly and `|` counts per line match.
- If the line 275 fix is taken, the writer checks that it parses: `required_for()` in `pilot_clip_trigger.gd` resolves, and tests/support/pilot_clip_trigger.gd is the only source ending in /pilot_clip_trigger.gd.
