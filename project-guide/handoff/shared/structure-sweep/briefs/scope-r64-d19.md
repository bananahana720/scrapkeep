# Scope of unit D19, round 64

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** D19: PILOT-CLIPS and ROSTER-LOOK describe the shipped pilot reaction router and Core, and a cite of a missing name in either fails a test (LEAD-388, plus the ROSTER-LOOK half of LEAD-390)

**Why.** I confirmed both leads at dc43f1daf.

**The router has shipped.** The pilot reaction router is in `src/presentation/hero_assets.gd`, with its data in `src/presentation/pilot_reactions.gd`.
- hero_assets.gd owns:
  - the six handlers `_pilot_event_0` to `_pilot_event_5`. `_connect_pilot_events()` picks one by argument count and warns once when a signal has six or more arguments.
  - `INTERRUPT_BLEND := 0.05`, which `_play()` uses when a no-blend clip cuts a playing one-shot.
  - `react()`, `_react_row()`, `_offer_queue()` (the queue slot), `_start_reaction()`, `_pilot_finished()` (ride hand-off to `RECOVER`, then the queued clip), `_to_base()` (the `BASES.flight` or `BASES.idle` loop at `BASE_BLEND`; with neither clip it warns once, then `_play_rest()` or stop and bone reset) and `_riding()`.
- pilot_reactions.gd owns `ROWS` (rows now carry `blend`, `queue` and `arg`), `BASES`, `BASE_BLEND`, `RIDE_PHASES`, `ENDS_ON_RIDE`, `RECOVER`, `clip_for()`, `rows_for()`, `signal_of()`, `arg_matches()` and `seat_idle()`.
- `seat_idle()` has two callers: `fit_worn_into()` in hero_assets.gd and `seat_pilot()` in `src/ui/class_preview.gd`.
- `_seat_pilot` no longer exists; `git grep` finds 0 hits in src or tools. The `near_arg` filter is gone too: the `arg` key replaces it. `class_clips` is still unused.
- Status of the five traps in section 0:
  1. Fixed: `_fit_pilot()` calls `_to_base` only `if animator is AnimationPlayer`.
  2. Fixed by the six handlers.
  3. Mitigated: `pilot_cannon.py` has `--no-shell`.
  4. Still true.
  5. Still true for `verify_pilot_drop.py`, but `verify_pilot_clips.py` now exists.
- Sections 0 and 3 still say "every clip starts with no blend", describe a `_seat_pilot` bone reset, call `near_arg` unused, list "five handlers, 0 to 4 arguments" and say "`_seat_pilot` becomes `_to_base`".

**The Core.** Section 1 of ROSTER-LOOK says every pilot rolls in a radius-0.98 glass bubble from `shell_base.spherical()`. The shipped Core is different:
- `SHELLS` in hero_assets.gd loads `world_one/shell_<pilot>.glb`, whose `Core` is the Hoberman lattice with `Hub_00`.. hubs. `sync_lattice()` keys on `Hub_00`, and the `<shell> lattice` check in `_check_models` (tests/hero_assets_test.gd) requires "no glass slot".
- Under the default ball look, `BallLooks.replate()` swaps that lattice mesh for plating. The default is `cutaway`: value 3.0 in the `ball_look` row of `src/movement/tuning.gd`, and `BallLooks.PLATED`.
- Glass `spherical()` hulls survive only in the old `assets/models/shell_{sable,rivet,kest}.glb`. `SHELLS` no longer loads them; `_check_models` (its `<shell> sphere` check) and `GLASS` in tests/cage_contract_test.gd still read them.

**The gimbal axes.** Section 0.7's art prompt says "outer ring pivots left-right, inner ring pivots front-back". The shipped axes are different:
- `counter_tilt()` in hero_assets.gd sets `Gyro.rotation = (rel.x, 0, 0)` and `GyroInner.rotation = (0, rel.y, 0)`.
- `gimbal()` in `tools/blender/shell_base.py` builds both rings upright, facing front. The outer ring is on the Pod's left-right axles, so it tips front-back. The inner ring is on bosses at top and bottom, so it swivels about the upright axis.
- Section 5 of PILOT-CLIPS ("Gyro turns about X, GyroInner about Y") and section 2 of ROSTER-LOOK already agree with the code.

**What the check reads.** `tests/unit/code_citations_case.gd`, run by `tests/unit_suite_test.gd`:
- For each page in `CITING` it collects every `LINE_CITATION` token: `x.gd|py|mjs|gdshader:N` or `#LN`, a backticked `` `:N``, or `x.md:N`. It requires the full list to equal `HISTORY`, the four sinkhole tokens, so a CITING page must hold zero such tokens, `.md` ones included.
- It parses three `SHAPES` of symbol cite: `(file.gd name)`, `` `a`, `b` and `c` in `file.gd` `` and `` `file.gd` `name` ``. Each named file must match exactly one `.gd` under res://src, res://tools and res://tests, and the name must sit on a non-comment line of that file. It also needs at least `MIN_CITATIONS` (230) cites in total.

**The scratch run.** I ran Godot 4.7.2 with HOME set to a scratch folder, on a copy of src, tools, tests and design-v3 in `/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/d19/`.
- The case as it is: PASS (20 checks).
- Both pages added to CITING: FAIL.
  - 136 line tokens. PILOT-CLIPS has 104 on 54 lines; ROSTER-LOOK has 32 on 20 lines.
  - Two "`hero_assets.gd _seat_pilot` (no such symbol)" failures, from PILOT-CLIPS lines 195 and 514.
  - ROSTER-LOOK has 0 missing names out of 41 parsed cites; PILOT-CLIPS has 37 parsed cites.
- Line tokens stripped and those two cites renamed: PASS, with 328 cites, at least 230 wanted.
- One planted `` `_no_such_router_name()` in `hero_assets.gd` `` added to that: FAIL, "PILOT-CLIPS.md: hero_assets.gd _no_such_router_name (no such symbol)". `seat_idle` and `arg_matches()` cited in `pilot_reactions.gd` pass.
- Neither page is in `scripts/ci/dated-records.json`. Its only design-v3 entries are HEFT-DESTRUCTIBLES and attack-reads.

**Size and the slice.** The full job is 136 line-token rewrites plus three prose rewrites. That is about three times D16, whose session handled 47 cites. Most of the 136 are PILOT-CLIPS cites into `tools/blender/*.py` from the wave-13 plan, and my enclosing-function mapping (in the scratch folder) shows nearly all of them have drifted to unrelated code. So each needs a lookup by meaning, not a mechanical swap.

I recommend a first slice that is whole by itself:
- all of ROSTER-LOOK: 32 tokens, section 1 and the 0.7 gimbal row
- the shipped-router passages of PILOT-CLIPS: 21 tokens and both `_seat_pilot` cites
- adding ROSTER-LOOK to `CITING`

That is about 53 tokens, about D16's size. The remaining 83 PILOT-CLIPS tokens, in sections 1.2, 2 rule 6, 4, 5, 6, 7, 8 and 10, and adding PILOT-CLIPS to `CITING`, go to a follow-up lead, D20.

**Overlap.** None at the file level with any in-flight unit or with T40 to T43. `tests/unit/code_citations_case.gd` is not a top-level test; T43 covers `tests/unit_suite_test.gd`, which D19 does not edit. D18 is file-disjoint. D18 replaces MOTION-SPEC's 20 by-line cites into ROSTER-LOOK, and frozen GROUNDING.md holds 17 more. D19 keeps every ROSTER-LOOK line at its number (567 lines), so neither unit has to land first. If D18 also edits `CITING`, the merge is a one-line union, and D19 should land first.

**Files it would change.**
- sketches/core-loop/design-v3/ROSTER-LOOK.md
- sketches/core-loop/design-v3/PILOT-CLIPS.md
- sketches/core-loop/tests/unit/code_citations_case.gd
- sketches/core-loop/design-v3/pilots/cannon.md

**Searches it ran.**
- git -C probe show dc43f1daf:scripts/ci/dated-records.json | grep -n -i -P 'PILOT-CLIPS|ROSTER-LOOK': 0 hits (its design-v3 entries are HEFT-DESTRUCTIBLES.md and research/attack-reads/ATTACK-READS.md only)
- git -C probe grep -n -P '\b(INTERRUPT_BLEND|arg_matches|_to_base|seat_idle|_seat_pilot|_pilot_event_\d|_connect_pilot_events|_react_row|func react\b|_pilot_finished|_fit_pilot|counter_tilt|_steer_pod|POD_TURN_SPEED|fit_shell_into|fit_pilot_into|_warn_once|clip_for|near_arg|class_clips)\b' dc43f1daf -- sketches/core-loop/src sketches/core-loop/tools: _seat_pilot 0, near_arg 0, class_clips 1 (clip_for body only), INTERRUPT_BLEND 2 (hero_assets.gd:30 const plus 1 use in _play), _pilot_event_0..5 6 defs plus 1 handlers array, _to_base 3 (def plus 2 calls), arg_matches 1 def plus 1 call in react(), seat_idle 1 def (pilot_reactions.gd) plus 2 callers (hero_assets.gd fit_worn_into, class_preview.gd seat_pilot)
- git -C probe grep -n -P 'pilot_reactions\.gd|seat_idle\(' dc43f1daf -- sketches/core-loop/src: 3 preloads (hero_assets, pilot_liveliness, class_preview), 2 seat_idle callers
- Godot probe on scratch copy (LINE_CITATION from the case): 136 tokens; PILOT-CLIPS 104 on 54 lines, ROSTER-LOOK 32 on 20 lines (list saved in scratchpad/d19/tokens.txt)
- Godot probe of _citations/_missing: PILOT-CLIPS 37 cites, 2 missing (hero_assets.gd _seat_pilot, lines 195 and 514); ROSTER-LOOK 41 cites, 0 missing
- perl scan for line pointers the regex misses: PILOT-CLIPS 2 (compile_check.sh:6 on line 316, asset_budgets.json:45 on line 510); ROSTER-LOOK 19 (docs/decisions.tsv rows x9, registry/asset_budgets .json x4, core-loop.toml:60/:162/:166, ':705' on line 136, 'lines 378 to 416' on line 9, brief.shell.md ':11, :15, :21' on line 413)
- git -C probe grep -n -P '(ROSTER-LOOK|PILOT-CLIPS)\.md(:|#L)\d' dc43f1daf: GROUNDING.md 17 (frozen), MOTION-SPEC.md 20 (D18), docs/decisions.tsv 3 (decision log), scripts/sketch-lint.test.mjs 2 (lint fixture 'PILOT-CLIPS.md:1'), pilots/cannon.md 1 (line 445 'PILOT-CLIPS.md:146', already drifted: the Cannon limits row is line 148), pilots/sable.md 1
- git -C probe grep -n -P '"contract".{0,80}(PILOT-CLIPS|ROSTER-LOOK)' dc43f1daf -- sketches/core-loop/src sketches/core-loop/assets: 1 (src/presentation/clips/rivet.json names 'PILOT-CLIPS.md sections 1.1 and 1.3', so keep that section numbering)
- git -C probe ls-tree -r --name-only dc43f1daf | grep brief.shell.md: 0 (tools/asset-forge removed in 3a131e64e), yet ROSTER-LOOK lines 413-414 and PILOT-CLIPS line 356 cite it by line
- git -C probe grep -n -P 'GyroInner|gimbal' dc43f1daf -- sketches/core-loop/tools sketches/core-loop/src sketches/core-loop/tests: axes set in counter_tilt() (hero_assets.gd) and gimbal() docstring in tools/blender/shell_base.py ('Gyro ... pivots on Pod's left-right axis; GyroInner ... pivots on that vertical axis')
- git -C probe grep -n -P 'models/shell_|"shell_%s' dc43f1daf -- sketches/core-loop/src sketches/core-loop/tests: 0 in src; 2 in tests (cage_contract_test GLASS, hero_assets_test _check_models), so the glass shells are test-only
- git -C probe grep -n -P '"ball_look"|ball_look' dc43f1daf -- sketches/core-loop/src/movement/tuning.gd: ball_look row value 3.0 of options [today, gyro, bell, cutaway], so cutaway is the default

**Parts.**
- **Rules for the whole slice.** 1. Edit in place and keep every line where it is: ROSTER-LOOK stays at 567 lines with each line on its own number (GROUNDING.md, which is frozen, and MOTION-SPEC.md cite it by line), and PILOT-CLIPS keeps its line count (pilots/cannon.md and docs/decisions.tsv cite it by line).
2. Keep the section numbers. rivet.json's `contract`, `tools/blender/pilot_clips.py` and the `scripts/sketch-lint.test.mjs` fixture name PILOT-CLIPS sections 1.1, 1.3 and 4.2 to 4.4, and line 1.
3. Replace each line cite by the code's name in a form the check parses, such as `name()` in `file.gd`, or by a section name for a `.md` cite. Read the cited content to find what was meant: nearly every line cite now points at unrelated code.
4. Never put a single backticked word just before a 'names in `file.gd`' list. My scratch run showed the list shape then reads that word as a cited name (`palette.gd STRIPPED`).
- **ROSTER-LOOK: the 32 line tokens.** One edit per line, on these lines:
- Line 9: `BUILD-SPEC.md:8`, `BIBLE.md:620` (AD-01), `VISUAL-LANGUAGE.md:3`, and the uncaught 'lines 378 to 416' (§9 already names it).
- Lines 136, 151 and 252: `BIBLE.md:645` becomes AD-04; on line 136 also drop the ', :705'.
- Line 145: `SKILL-BAR.md:35`.
- Lines 259, 263, 265, 349 and 538: `VISUAL-LANGUAGE.md:N` becomes its section name.
- Lines 272 to 279 (the named-node list and the lineup):
  - `shell_sable.py:179` (RopeExit), `shell_kest.py:228` (VaneL/VaneR), `shell_tarn.py:120`, `shell_tally.py:134` and `shell_cannon.py:20` each become the recipe function or constant that makes those nodes.
  - `shell_rivet.py:140` becomes `stacks()`, or whatever holds the `common.mix` fur.
  - `shell_kest.py:179` (crest and beak) becomes its function.
  - `pilot_tarn.py:24` becomes the `ASH` constant, already named on that line.
  - `PROMPTS.md:380` becomes the prompt's section.
- Line 297: `shell_sable.py:24`, the pod ceiling constant.
- Line 397: `design-v3/HANDOFF.md:11`, by section.
- Line 401: `ALPHA-PLAN.md:152`, principle 16.
- Lines 413 to 414: `brief.shell.md:3` and the uncaught ':11, :15, :21', `core-loop.toml:60, :162` and `:166`. `tools/asset-forge` is no longer in the repository (removed in 3a131e64e), so state that in the present tense and drop the line pointers.
- Line 496: `pilot_tarn.py:22`, the `import rig_pilot` line.
- Line 522: `:66` (the ancient colour in `shell_cannon.py`) becomes its constant; `pilot_cannon.py:474-476` becomes `main()` writing the shell unless `--no-shell` is passed.
- Line 539: `VISUAL-LANGUAGE.md:391` and `BUILD-SPEC.md:8`.

Leave the `docs/decisions.tsv:N` and `asset_budgets.json` / `registry .json:N` cites: the check does not read them, and they are not tests or tools.
- **ROSTER-LOOK section 1 (lines 175 to 188): the shipped Core.** Rewrite the 14 lines, line for line, against the shipped Core:
- `SHELLS` in `hero_assets.gd` loads each pilot's `world_one/shell_<pilot>.glb`, whose `Core` is the Hoberman lattice with its hub empties (`sync_lattice()` in `hero_assets.gd` keys on `Hub_00`) and no glass slot.
- Under the default `cutaway` look, `replate()` in `ball_looks.gd` swaps the lattice mesh for plating with a camera-facing window.
- The radius-0.98 glass hull from `spherical()` in `tools/blender/shell_base.py` survives only in the old `assets/models/shell_sable|rivet|kest.glb`, which `SHELLS` no longer loads and which `_check_models` (the `<shell> sphere` check) and `cage_contract_test.gd` (`GLASS`) still read.

Keep the camera paragraph (`speed_arm` in `chase_camera.gd`) and the head-size numbers, and say the decal path by name (`_core_decal_code()` in `cosmetic_presentation.gd`) only if the code still does what the line says. Line 188's test claim already matches `_check_models`.
- **ROSTER-LOOK section 0.7, the 'Cockpit gimbal' row (line 132): the shipped axes.** Replace 'The outer ring pivots left-right, the inner ring pivots front-back' with the shipped axes: both rings stand upright facing the front; the outer ring turns on axles at its left and right sides, so it tips front-back; the inner ring turns on bosses at its top and bottom, so it swivels about the upright axis. Copper pivot bosses show at each axis. This matches `gimbal()` in `tools/blender/shell_base.py` and `counter_tilt()` in `hero_assets.gd` (`Gyro.rotation.x`, `GyroInner.rotation.y`). The row is an art prompt and is not run as code, so nothing a player sees changes.
- **PILOT-CLIPS sections 0 and 3, plus the `_seat_pilot` cites in sections 2 and 9.** Rewrite line for line in the present tense. 'What exists today' (lines 20 to 55) becomes what shipped:
- The router (line 37):
  - `_connect_pilot_events()` connects each signal with a row through one of six handlers, `_pilot_event_0` to `_pilot_event_5`, and warns once for six or more arguments.
  - `react()` filters rows with `arg_matches()` in `pilot_reactions.gd`; this replaces `near_arg`.
  - `_react_row()` keeps strict priority and per-clip cooldowns, and `_offer_queue()` holds one queued row.
  - Rows carry `blend`, and `_play()` adds `INTERRUPT_BLEND` when a no-blend clip cuts a playing one-shot.
  - `class_clips` is still unused.
- The seat (line 39): `_pilot_finished()` hands a ride-ending clip to `RECOVER`, then plays the queued clip, then calls `_to_base()`. `_to_base()` plays `BASES.flight` while `_riding()`, else `BASES.idle`, at `BASE_BLEND`. Without either clip it warns once and falls back to `_play_rest()` or a stop and bone reset. Previews seat with `seat_idle()` in `pilot_reactions.gd`, called from `fit_worn_into()` in `hero_assets.gd` and `seat_pilot()` in `class_preview.gd`.
- Line 41: the rescue cage now plays `unlock` and `idle_loop` too.
- Line 47: the 13 test line cites become test-file plus function names, for example `check_table_rule()` in `pilot_reactions_test.gd`, `_rig()` in `pilot_tarn_asset_test.gd`, `_pilot()` in `pilot_tally_asset_test.gd` and `check_rig()` in `pilot_cannon_asset_test.gd`. Confirm each by reading the test.
- Traps (lines 51 to 55): 1 and 2 are fixed (name the guard and the six handlers); 3 is guarded by `--no-shell` in `pilot_cannon.py` `main()`; 4 still holds (`OUT` in `anim_pilot_reactions.py`); 5 still holds for `verify_pilot_drop.py` `main()`, while `verify_pilot_clips.py` checks the shipped set.

Line 18: `anim_pilot_reactions.py:297` becomes the function that holds the (E - 1) / 30 length convention.

Section 3 (lines 195 to 208): restate the rules as the shipped behaviour of `_to_base()`, `_pilot_finished()`, `_offer_queue()`, `ENDS_ON_RIDE` and `RECOVER`, and replace `tests/pilot_reactions_test.gd:148` with its function name.

Also fix:
- line 191: `tests/pilot_reactions_test.gd:49`, by name.
- line 514: `_seat_pilot()` becomes 'before PE-0'; `_to_base()` now keeps a base loop playing.

Optional, same slice: change `pilots/cannon.md` line 445 'PILOT-CLIPS.md:146' to 'PILOT-CLIPS section 1.2'.
- **code_citations_case.gd: add ROSTER-LOOK to CITING.** Add `"res://design-v3/ROSTER-LOOK.md"` to `CITING`, sorted with the existing entries. Leave `HISTORY` and `MIN_CITATIONS` (230) unchanged. With both pages added the count rose to 328 in the scratch run, so the floor still guards an empty parse. Optional: rename the two labels that say 'park pages and park files' to 'cited pages', which changes no expected value. Show the guard in the PR text with an uncommitted planted cite, for example `` `_no_such_core_name` in `pilot_reactions.gd` `` on ROSTER-LOOK, failing the case through a `-s` probe (the method of the unit-case-direct-probe memory), then reverted.

**Left, with reasons.**
- The other 83 PILOT-CLIPS line tokens: section 1.2's limits table (lines 143 to 148), section 4.1 to 4.4's route tables, pose vocabulary and baking rules (lines 216 to 299, about 50 tokens into tools/blender/*.py), section 5 (lines 344 and 356), section 6's verifier (lines 373 to 396), section 7 (lines 408, 425, 437 and 441), section 8's PE-0 and per-pilot scopes (lines 463 to 488), section 10 (`:9`, `:28` into export_presets.cfg), and the uncaught `compile_check.sh:6` (line 316). Adding PILOT-CLIPS to `CITING` waits for these too. Propose them as follow-up lead D20; a writer resolves each by reading the cited content, since my enclosing-function map shows almost all have drifted.
- The `docs/decisions.tsv:N` cites on both pages: the decision log is append-only, and the check does not read `.tsv`.
- The `asset_budgets.json:45` and `registry.d/*.json:N` cites: data files, not tests or tools, and the check does not read them. Name the key instead only if the writer touches that line anyway.
- MOTION-SPEC.md, the registry `exception_why` rows, CUSTOMIZE.md, COSMETICS-ART-BRIEFS.md and PAINT-TRACE belong to D18. GROUNDING.md is frozen.
- docs/decisions.tsv's three by-line cites into PILOT-CLIPS: it is a decision log; leave them.
- The old glass shells `assets/models/shell_{sable,rivet,kest}.glb`, `spherical()` and the `<shell> sphere` check stay. Tests still read them. Deleting them would be its own delete unit, so list them only as a delete candidate.

**Done looks like.** ROSTER-LOOK.md has no LINE_CITATION token and no uncaught pointer into tests or tools, and it is still 567 lines with each line on its own number. Section 1 describes the shipped lattice Core, the cutaway plating and the test-only glass shells. The 0.7 gimbal row gives the shipped axes. PILOT-CLIPS sections 0 and 3 describe the shipped router by name: the six handlers, `INTERRUPT_BLEND`, `arg_matches()`, `_to_base()`, `seat_idle()`, `_offer_queue()`, `_pilot_finished()`, `BASES` and `RECOVER`, with file and owner. PILOT-CLIPS has no `_seat_pilot` cite and no line token in lines 18 to 55 or 191 to 208, and keeps its line count. `CITING` in tests/unit/code_citations_case.gd lists ROSTER-LOOK, and `unit_suite_test` passes. A planted missing name on ROSTER-LOOK fails the case; the planted line is shown in the PR text and not committed. A new pool lead covers the other 83 PILOT-CLIPS line tokens and adding PILOT-CLIPS to `CITING`. npm run check:docs, check:project, sketch:lint and one plain `npm run sketch:fast -- --base origin/entropy/gate` are green.

**Focused tests.**
- sketches/core-loop/tests/unit_suite_test.gd (runs tests/unit/code_citations_case.gd); during editing run the case through a `-s` SceneTree probe, as in the unit-case-direct-probe memory
- npm run check:docs
- npm run check:project
- npm run sketch:lint
- npm run sketch:fast -- --base origin/entropy/gate (one plain call)

**Risks.**
- Line drift: an edit that adds or removes a line in ROSTER-LOOK moves the 17 frozen GROUNDING.md cites and the 20 MOTION-SPEC cites. Edit line for line and compare `wc -l` and `git diff --stat` before and after.
- The list shapes misread nearby backticked words. A replacement such as `` `ADR-x`, `BRASS` in `palette.gd` `` cites `ADR-x` as a name in palette.gd. Run the probe after each section.
- Renaming a PILOT-CLIPS section breaks the `contract` string in rivet.json, the docstring in tools/blender/pilot_clips.py and the sketch-lint fixture. Keep the numbers.
- The writer may describe shipped behaviour wrongly (for example the queue rule or the fallback order in `_to_base`). Each sentence names the function it describes, so a reviewer can check it against hero_assets.gd.
- sketch:fast's plain call waits for a machine slot (2,900 s seen). Use the `-s` probe for the edit loop and keep one plain call for the end.

**Not settled.**
- Whether the coordinator accepts the slice: ROSTER-LOOK in `CITING` now, PILOT-CLIPS in `CITING` with follow-up D20. The alternative is one writer clearing all 136 tokens; I judge that too big for one session, at about three times D16's 47 cites.
- Whether D18 also plans to edit `CITING` in code_citations_case.gd. MOTION-SPEC is outside res://, so it cannot join; CUSTOMIZE.md and COSMETICS-ART-BRIEFS.md could. If D18 edits it, land D19 first and merge the two lines.
- I did not check every phrase of section 1 against code, for example whether `_core_decal_code()` still prints at local z 0.35 and up. The writer checks each claim it keeps.
- Whether to include the one-line fix of pilots/cannon.md line 445 (it cites `PILOT-CLIPS.md:146`, already drifted). It is not named in the brief; I listed it as optional.
- The meaning of each drifted .py line cite. My enclosing-function map in scratchpad/d19/enclose.txt shows where each number points now, not what it meant, so the writer must resolve each one by its content.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- No missed reader of either page breaks a test. I searched `git grep -n -P 'ROSTER|PILOT-CLIPS|design-v3/' dc43f1daf` across scripts, tests, tools and src, excluding .md. No test or script opens ROSTER-LOOK.md or PILOT-CLIPS.md. `code_citations_case.gd` has no other reader: `git grep code_citations` hits only pool.tsv. `unit_suite_test.gd` loads cases from `CASE_DIR` (res://tests/unit/) and is in `ALWAYS` in scripts/sketch-fast.mjs, so the plain call always runs it.
- The scout's keep-section-numbers rule misses several pins. These name sections, not line numbers: `src/presentation/clips/roster.json` ("sections 1.1, 1.2 and 2"), `clips/tally.json` (`sheet`), `tools/blender/render_pilot_clips.py` (section 7.1), `tools/blender/verify_pilot_clips.py` (sections 6 and 8), `tools/blender/shell_base.py` `finish()` docstring (ROSTER-LOOK section 3 rule 6), `tools/blender/world_one/shell_rivet.py` (ROSTER-LOOK 0.7), `shell_tally_plates.py`, `shell_cannon_plates.py` and `shell_tarn_plates.py` (sections 0.3, 2 and 5), `tests/world_one_shell_kest_test.gd` (section 3 rule 3), `tests/pilot_tarn_asset_test.gd` (section 6, inside a failure string), and the registry `exception_why` rows (section 5, owned by D18). None of them reads the page, but every section number has to stay.
- `sketches/core-loop/design-v3/pilots/sable.md` line 304 cites `PILOT-CLIPS.md:118-122`, which has already drifted onto the 1.2 heading. This is the same kind of cite as the cannon.md line 445 cite the scout made optional. Fix both or neither.

**Claims in the scope that are wrong.**
- Count: ROSTER-LOOK's 32 line tokens sit on 23 lines, not 20. I re-ran LINE_CITATION through perl on `git show dc43f1daf:.../ROSTER-LOOK.md`: 32 tokens on lines 9, 136, 145, 151, 252, 259, 263, 265, 272, 274 to 277, 279, 297, 349, 397, 401, 413, 496, 522, 538 and 539. PILOT-CLIPS gives 104 tokens on 54 lines, which matches the scout.
- The reason given for keeping every line where it is does not hold. GROUNDING.md (frozen, last changed 26 Nov) and MOTION-SPEC.md already point at the wrong lines of ROSTER-LOOK: the 41-line ballot and cutaway block at lines 11 to 52 was added on 13 November. For example, GROUNDING:69 cites `ROSTER-LOOK.md:106` for 'No glass bubble or dome', but that row is now the 'Forbidden' row near line 173. LEAD-387 already records that MOTION-SPEC has drifted. The PILOT-CLIPS cites from pilots/cannon.md:445 and sable.md:304 have drifted too, and docs/decisions.tsv is a historical log. Keeping line counts costs nothing, so it can stay a preference, but nothing downstream depends on it. The section 1 rewrite does not have to match line for line.
- Section 1 of ROSTER-LOOK is the dated 'why' section ('## 1. The problem with today's sphere'; line 7 reads 'Sections 1 to 3 say why the sphere changes'). It is not a spec of the current Core. The shipped Core already has its own home on the page: 'The cutaway as built (13 November 2026)', lines 20 to 52. Rewriting section 1 line for line as a description of the shipped lattice and plating would put the same fact in two places, which breaks rule 6.
- Minor: `_to_base()` falls back to `_play_rest()` only when `after_clip` is true, that is when a clip has finished. When called from `_fit_pilot()` with no base clip, it stops and resets the bones. If `ult_ride_loop` is missing it plays `BASES.idle` first. The dispatcher between the six handlers and `react()` is `_on_pilot_event()`, which the scout's list leaves out. `react` is also declared in `src/combat/enemy.gd`, and `_fit_pilot` and `_play` exist in several files, so every cite must name `hero_assets.gd`. The parsable shapes do that anyway.

**Overlap with the unit in flight.**
- None at file level with T37, T38, T39, C30, G59 or G60. D19 only cites `_check_models` in `tests/hero_assets_test.gd`, which T39 owns, and does not edit it. T39 removes only comments, and the citation check accepts only names on non-comment lines, so the cite survives T39.
- No overlap with T40 to T43. `tests/unit/code_citations_case.gd` is not a top-level test. T43 owns `tests/unit_suite_test.gd`, which D19 only runs.
- Possible overlap with D18 on `tests/unit/code_citations_case.gd`, if D18 is scoped to add CUSTOMIZE.md or COSMETICS-ART-BRIEFS.md to `CITING`. MOTION-SPEC is outside res:// and cannot join the list. The briefs should give `code_citations_case.gd` to D19 alone this round. If D18 must touch it, land D19 first and merge the two `CITING` additions as a one-line union.
- D18 turns MOTION-SPEC's by-line cites into ROSTER-LOOK into section cites. It must cite by section number, not by heading text, because D19 may reword the section 1 heading. With that rule the two units need no landing order between them.

**The plan the check recommends.** Keep the scout's slice: all of ROSTER-LOOK plus the router passages of PILOT-CLIPS and its two `_seat_pilot` cites, then add ROSTER-LOOK to `CITING`. The other 83 PILOT-CLIPS tokens go to follow-up lead D20. Change one part so the unit leaves less prose. Section 1 of ROSTER-LOOK should not become a second description of the shipped Core. Instead:
1. Put section 1 into the past tense and date it, for example "Before wave P-D (10 October 2026) every pilot rolled in the same clear bubble". Keep its numbers and the camera paragraph.
2. Add one sentence that sends the reader to "The cutaway as built". The sentence names `SHELLS` in `hero_assets.gd` (the `world_one/shell_<pilot>.glb` lattice Core, keyed by `sync_lattice()` on `Hub_00`) and `replate()` in `ball_looks.gd` under the default cutaway (`ball_look` value 3.0 in tuning.gd).
3. Turn the closing test paragraph into: the radius-0.98 glass hull from `spherical()` now lives only in the old `assets/models/shell_{sable,rivet,kest}.glb`, which `SHELLS` no longer loads and which `_check_models` in `hero_assets_test.gd` and `GLASS` in `cage_contract_test.gd` still read.

Fix the 0.7 gimbal row as the scout planned: the outer `Gyro` tips front-back about the left-right axles, and the inner `GyroInner` swivels about the upright axis, per `counter_tilt()` in `hero_assets.gd`.

Treat line preservation as a preference, not a rule, because every downstream by-line cite has already drifted. Everything else in the scout's plan stands. That covers the token rewrites by meaning, PILOT-CLIPS sections 0 and 3 rewritten by name, `CITING` gaining one entry with `HISTORY` and `MIN_CITATIONS` unchanged, and the planted-name proof through a `-s` probe that is shown in the pull request text but not committed.

**What the brief must carry.**
- Do not edit project-guide/handoff/shared/structure-sweep/pool.tsv or units.tsv. Write the follow-up lead in the report: the 83 remaining PILOT-CLIPS line tokens, in sections 1.2, 2 rule 6, 4, 5, 6, 7, 8 and 10 plus the uncaught `compile_check.sh:6`, and adding PILOT-CLIPS to `CITING`. The coordinator adds the pool row (STRUCTURE-SWEEP, Gate flow step 5).
- D19 alone owns `tests/unit/code_citations_case.gd` this round. Add only `res://design-v3/ROSTER-LOOK.md` to `CITING`, sorted. Leave `HISTORY`, `MIN_CITATIONS` (230) and every plant check unchanged. Relabelling the two 'park pages' checks is optional and must change no expected value.
- Keep every section number on both pages. The pins are the `contract` in clips/rivet.json, the `source` in clips/roster.json, the `sheet` in clips/tally.json, the docstrings of `tools/blender/pilot_clips.py`, `render_pilot_clips.py` and `verify_pilot_clips.py`, the `shell_base.py` `finish()` docstring (ROSTER-LOOK section 3 rule 6), `shell_rivet.py` (0.7), the shell plate recipes (0.3, 2 and 5), the `tests/world_one_shell_kest_test.gd` comment (3 rule 3), the `pilot_tarn_asset_test.gd` failure string (section 6) and the sketch-lint fixture.
- ROSTER-LOOK has 32 tokens on 23 lines: 9, 136, 145, 151, 252, 259, 263, 265, 272, 274 to 277, 279, 297, 349, 397, 401, 413, 496, 522, 538 and 539. When done, the perl or `-s` probe of LINE_CITATION over ROSTER-LOOK must print 0.
- Keeping line counts is a preference. GROUNDING.md (frozen), MOTION-SPEC.md, pilots/cannon.md:445, pilots/sable.md:304 and docs/decisions.tsv already point at drifted lines. Never edit GROUNDING.md or docs/decisions.tsv. Fix both pilots/*.md cites by section or neither, and if both, add `design-v3/pilots/sable.md` to the files list.
- In section 1, do not duplicate 'The cutaway as built'. Date the section as the pre-P-D problem and send the reader to the cutaway section for the shipped Core in one sentence.
- Router facts to state exactly:
- `_connect_pilot_events()` routes through `_pilot_event_0` to `_pilot_event_5` into `_on_pilot_event()` and then `react()`.
- `react()` skips `pending` rows and rows that fail `arg_matches()` in `pilot_reactions.gd`.
- `_play()` raises a zero blend to `INTERRUPT_BLEND` only when it cuts a one-shot that is not a base or rest clip. Rows may carry `blend`.
- `_to_base()` plays `BASES.flight` while `_riding()`, falling back to `BASES.idle`, at `BASE_BLEND`. With neither clip it warns once, then uses `_play_rest()` only after a finished clip, otherwise stop and bone reset.
- `seat_idle()` in `pilot_reactions.gd` has two callers: `fit_worn_into()` in `hero_assets.gd` and `seat_pilot()` in `class_preview.gd`.
- `rescue_site.gd` now has `UNLOCK_CLIP` and `IDLE_CLIP` (`idle_loop`), and `_visual_state()` still plays slump, heave and big_cheer.
- Cite every router name with its file in a shape the check parses. `react`, `_play` and `_fit_pilot` exist in other files too. Never put a lone backticked word right before a 'names in `file.gd`' list. Run the `-s` probe of the case after each section.
- Keep the planted-name proof out of the commits. Show it in the pull request text, for example `_no_such_core_name` in `pilot_reactions.gd` failing the case with 'ROSTER-LOOK.md: pilot_reactions.gd _no_such_core_name (no such symbol)'.
- Checks: `npm run check:docs`, `npm run check:project`, `npm run sketch:lint` and one plain `npm run sketch:fast -- --base origin/entropy/gate`. unit_suite_test is in sketch-fast's `ALWAYS` list, so the plain call runs it.
