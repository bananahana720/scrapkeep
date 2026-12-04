# Scope of unit G49, round 58

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G49: lint rule L26 for one-line forwarding copies (LEAD-69)

**Why.** LEAD-69 is real and still growing. Reviews caught C4's one copy (juice.gd stop_ms_for, removed in c0505dc4d) and B4's seventeen (Parts forwards, removed in 421645fd8) by hand. At tip 0367db836, 17 real forwarding copies remain in src and tools, four of them B4 leftovers in parts.gd. A scratch detector built from sketch-lint's own logical-line reader finds 145 functions in src+tools whose whole body is one call to a same-named function. Of those, 111 call a script (102 through a preload alias, 9 through a class_name). The rest are excluded: 3 call a const dictionary (ROWS.has, IDS.has), 29 call a member object, and 2 are super.name() overrides (mind_hand._update_flash, warden.set_tint).

Sorting the 111 shows a narrow rule separates copies from legitimate wrappers by construction. It flags only a top-level function that is `static` or private (leading underscore), whose single statement is `X.name(args)` or `return X.name(args)`, where X is a preload alias or class_name script, the callee is the same name (or the name without its leading underscore), and the arguments are exactly the parameters in order. That shape flags 33 functions in 13 files and nothing legitimate outside one known facade:
- 17 real copies.
- 16 statics in src/core/stage_defs.gd. These are a stage-table interface: the script is passed as a value (context.gd:46 `var stages = StageDefs`, terrain.gd:76, music_rows.gd:167/193/197), and LEAD-28 owns that facade.

The rule leaves out 78 legitimate thin wrappers (AGENTS.md rule 7):
- 26 alpha/park/slice_defs statics bound to their own DEFS table.
- 9 enemy `parts()` bound to EnemyCasting.
- 4 Waking/MindAttacks bound to FAMILIES.
- 6 Parts wrappers bound to offer_ops()/row/maker data.
- 11 instance wrappers that bind member state.
- 2 engine `_draw` overrides.
- 20 public instance duck-typed contracts. These include boss.arrival_heading and build.roll_cobalt_boss_picks, called after has_method; the 15-method posture_sweep Table stand-in; and the 2 kinetic_sheet_capture dummies.

It also misses one copy, presentation/warden_ring.gd crack_backing, a public instance method. A per-function shrink-only list of 33 keys catches the next copy at push time for about 60 lines of lint and about 60 lines of test, in 0.3 s. Weighed alternatives:
- Flag every one-call same-name body and list the legitimate ones: rejected, 78 permanent list entries that never shrink.
- Per-file count shape: rejected, a swap inside a listed file would pass.
- Review checklist only: rejected, that is what let 17 through.

**Files it would change.**
- scripts/sketch-lint.mjs
- scripts/sketch-lint.test.mjs
- scripts/sketch-lint.baseline.json

**Searches it ran.**
- Scratch archive: git -C <probe> archive 0367db836 sketches/core-loop/src sketches/core-loop/tools sketches/core-loop/tests sketches/core-loop/project.godot scripts/sketch-lint.mjs scripts/sketch-lint.test.mjs scripts/sketch-lint.baseline.json | tar -x -C /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g49/tree. It holds 646 .gd files under src and 137 under tools; project.godot has no [autoload] section.
- Broad scratch detector (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g49/bin/detect.mjs): any function, any indent, one-statement body calling recv.same_name(...). Found 145: alias 102 (53 with the same args, 49 with different args), class_name 9 (all different args), member 29, const-dict 3, super 2. Rows are in /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g49/rows.tsv.
- Proposed rule shape (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g49/bin/rule.mjs) on src+tools: total 33 in 13 files, 0.29 s. Planted-text check (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g49/bin/plant.mjs): flags these 5 cases: static return form, multi-line params with a bare call, inline one-line body, private _row->row with a comment line in the body, class_name receiver. Passes these 9 cases: bound extra argument, swapped arguments, different name, public instance method, const-dict receiver, member receiver, super.set_tint, two-statement body, call inside an expression.
- Callers of the flagged forwarders (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g49/bin/callers.mjs, which counts <alias-or-class_name>.name across src/tools/tests): parts.micro_mutation 11 calls in 2 files; has_micro_mutation 2/2; grapple_mutation_id_of 4/2; grapple_mutation 2/1; maker_sets.maker_of 11/6; build.resolve 0; camp_sandbox.name_of 7/2; tune_moments theme_of 1 and manifest_of 1 (tests only); camp_lines.is_won 4/1 (test); customize_page.owns 1 (test); odds_readout.odds_for 2/1 (tests/unit/ui_owners_case.gd:39 pins 'OddsReadout.odds_for forwards to Parts.odds_for'); park_graph._pay 1 (tests/pocket_draw_test.gd:204); reward_ceremony.relic_of 0 outside its own file.
- git grep -n -P '\b\w+\.(micro_mutation|has_micro_mutation|grapple_mutation_id_of|grapple_mutation)\(' 0367db836 -- sketches/core-loop: Parts.* callers are src/combat/micro_mutations.gd (2), src/combat/orbital_satellites.gd (12), src/combat/grapple_mutations.gd (3) and src/presentation/grapple_rig.gd (3). micro_mutations.gd and grapple_mutations.gd are LEAD-167's files, which C24 will touch.
- git grep -n -P '(=|:=|\(|,)\s*(StageDefs|DefaultStages|Stage)\s*(\)|,|$)' 0367db836 -- sketches/core-loop/src sketches/core-loop/tools: 5 sites. StageDefs is passed as a value (context.gd:46, terrain.gd:76, music_rows.gd x3), so its 16 statics are an interface, not copies.
- Bare (non-call) uses of each flagged name inside its own file: 0 for all of them. No flagged forwarder is passed as a Callable.
- git grep -c -P '\bL26\b' 0367db836: hits only icon SVGs, a .glb, a pin fixture, a README and generate_icons.py. The id is free in scripts/ and the docs. git grep -l 'sketch-lint\.baseline|BASELINE_RULES' -- scripts: words-on-screen-receipt.mjs, pre-push.test.mjs and sketch-nightly.mjs read the file. None of them pins the list of rules.
- git grep -n -P '^const (\w+)\s*(:\s*\w+\s*)?:?=\s*\w+\.\1\s*$' 0367db836 -- src tools: 95 same-name constant re-exports in 35 files, the C4 SPINE_CAP_MS shape. Out of scope here.
- git grep -n '_hp_of' 0367db836: combat.gd:722, 1058 (the forward), 1080. combat.gd is owned by C22.

**Parts.**
- **scripts/sketch-lint.mjs: BASELINE_RULES.** Add `L26: { shape: "keys", keyOf: (item) => item.key, filesOf: (key) => [key.split(":")[0]] }` after L24, mirroring L14 and L21, so a renamed or split file carries its entries through baselineGrowth and renamesSince.
- **scripts/sketch-lint.mjs: new export function lintL26(files).** Place it beside lintL23 and lintL25. It builds a set of class_name names from the files given, then for each file adds its top-level `const X := preload/load("res://....gd")` aliases. It walks the existing logicalLines(text) and finds a top-level `^(static\s+)?func\s+NAME\s*\((params)\)\s*(->[^:]+)?:\s*(inline body)?` declaration. Body lines are the following logical lines that begin with whitespace; comments are already stripped. If the body is exactly one statement matching `^(?:return\s+)?X\.CALLEE\(([^()]*)\)$` with X in the alias or class set, CALLEE equal to NAME or to NAME without its leading underscores, the function static or underscore-named, and the argument list equal to the parameter names in order (names cut at whitespace, ':' or '='), it returns `{rule: "L26", path, line, key: `${path}:${NAME}`, message}`. Message: `${NAME}() only hands its arguments to ${X}.${CALLEE}(); call that from the callers and delete this copy`. An empty input returns one finding: 'read no scripts under src/ or tools/, so L26 checked nothing; run the lint from a full checkout', as L20 and L23 do. Do not reuse gdFunctions: it drops the line number, the static flag and the parameters. Add no comment.
- **scripts/sketch-lint.mjs: lintSketch.** Inside `if (sketch === "core-loop")`, after toolFiles is built: `findings.push(...lintL26([...srcFiles, ...toolFiles.filter((file) => file.path.endsWith(".gd"))]))`. The tests folder is not scanned (LEAD-69 names src and tools).
- **scripts/sketch-lint.baseline.json.** Run `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm `git diff` adds only an "L26" list and changes no other rule. The list has 33 keys:
- src/build/build.gd:resolve
- src/build/maker_sets.gd:maker_of
- src/build/parts.gd: micro_mutation, has_micro_mutation, grapple_mutation_id_of, grapple_mutation
- src/combat/actives/active_rack.gd:_row
- src/combat/combat.gd:_hp_of
- src/core/camp_lines.gd:is_won
- src/core/stage_defs.gd: of, is_last, world_of, local, first_of, last_of, worlds, is_world_last, is_run_last, synergy_in_play, part_in_play, parts_listed, packs, elite, elite_arrival, has_vault (16)
- src/presentation/reward_ceremony.gd:relic_of
- src/presentation/tune_moments.gd: theme_of, manifest_of
- src/ui/customize_page.gd:owns
- src/ui/odds_readout.gd:odds_for
- src/world/camp_sandbox.gd:name_of
- tools/park_graph.gd: _pay, _within
All paths are prefixed with sketches/core-loop/.
- **scripts/sketch-lint.test.mjs: planted-text test.** Import lintL26. Test 'L26 flags a static or private function whose one call hands its arguments to the same name on another script, and passes bound, reordered, renamed, public-instance, super, dictionary and member calls'. Feed two files: one declares class_name Shared, the other holds the planted cases. Flagged (assert the exact formatFinding lines): static return form; void bare call with multi-line params; inline one-line body; private `_row(id)` -> `Owner.row(id)` with a comment line in its body; class_name receiver. Passed: `Owner.bound(ROWS, stage)`, `Owner.swapped(b, a)`, `Owner.other(a)`, a public instance `contract(a)`, `ROWS.has(id)` on a const dictionary, `helper.held(a)`, `super.set_tint(c)`, a two-statement body, and `return Owner.more(a) + 1`. Also assert lintL26([]) gives the 'checked nothing' finding.
- **scripts/sketch-lint.test.mjs: live-tree test.** Copy the L23 live-tree test. `const raw = lintSketch("core-loop").filter((item) => item.rule === "L26")`. Assert that baselineFrom(raw).L26 deep-equals the checked-in baseline.L26, that applyBaseline(raw, {L26: baseline.L26}, () => true) is empty, and that a planted extra finding (`{...raw[0], key: `${raw[0].path}:planted_copy`}`) comes back as an L26 finding. Also assert baselineGrowth({L26: baseline.L26}, {L26: [...baseline.L26, 'sketches/core-loop/src/x.gd:y']}) gives one BASELINE finding. Because the tree really holds offences, this test also proves lintSketch calls L26, which closes the wiring gap LEAD-359 reports for L25.

**Left, with reasons.**
- Do not delete the 17 real copies in G49. Hard limit 4 lets a unit delete only code it replaced, and G49 replaces none. Their callers reach into src/combat/micro_mutations.gd and grapple_mutations.gd (C24's LEAD-167 files) and combat.gd (C22). Two tests pin the forwards themselves (ui_owners_case.gd:39 OddsReadout.odds_for; camp_scrapbook_test.gd:80/121 CampLines.is_won), so a deletion must move those checks to the owner, not drop them. And the deletions would pull Godot tests into what is otherwise a Node-only unit. Propose a later delete unit whose brief names them. Slice 1, after C24 lands: parts.gd's four PartMutations forwards (callers orbital_satellites 12, micro_mutations 2, grapple_mutations 3, grapple_rig 3), maker_sets.maker_of (maker_bonuses, shop, 4 tests) and build.resolve (no callers; update the src/build/SEAMS.md:50 line). Slice 2: the single-file shorthands active_rack._row, reward_ceremony.relic_of, camp_lines.is_won, customize_page.owns, camp_sandbox.name_of, tune_moments.theme_of/manifest_of, odds_readout.odds_for, park_graph._pay/_within. combat.gd:_hp_of waits for C22.
- stage_defs.gd's 16 listed statics: leave them to LEAD-28. StageDefs is the value of ctx.stages (context.gd:46) and the default table in terrain.gd and music_rows.gd, so removing them means choosing AlphaDefs as the default table. That is a separate decision.
- warden_ring.gd crack_backing (a public instance copy of BossPlate.crack_backing) is not flagged. Widening the rule to public instance methods would list 20 duck-typed contracts for good. Name it as a delete candidate in the report instead.
- The 95 same-name const re-exports (`const X := Other.X`, the C4 SPINE_CAP_MS shape) in 35 files are a separate lead. Do not add them to L26.
- Inner-class functions and tests/ are not scanned. Inner classes hold the posture_sweep and kinetic_sheet_capture stand-ins, which are legitimate.
- No edit to STRUCTURE-SWEEP.md, pool.tsv or units.tsv. The Gate writes the records.

**Done looks like.** `npm run sketch:lint` passes on the branch and prints L26=33 in its 'baseline entries' line. Planting a pass-through static `func x(a): return Other.x(a)` in any src or tools script makes the lint fail with an L26 finding, and adding its key to the baseline fails --base with a BASELINE growth finding. Deleting any listed forwarder gives 'L26 (...) no longer offends: remove from baseline'. The baseline diff adds only the L26 list. The two new tests pass, and they fail if lintSketch's L26 call is removed or the rule stops matching any planted case. No .gd file changes. The draft PR against entropy/gate lists the 33 entries split into 17 copies and 16 stage_defs interface statics, the 78 wrappers left out by design, the one known miss (warden_ring.crack_backing), and the proposed two-slice delete unit.

**Focused tests.**
- node --test scripts/sketch-lint.test.mjs
- npm run sketch:lint
- node scripts/sketch-lint.mjs --sketch core-loop --base origin/entropy/gate
- npm run lint:js
- node scripts/ci/format-changed.mjs --base origin/entropy/gate
- npm test (covers the Node suite, including scripts/hooks/pre-push.test.mjs, which reads the baseline)
- one plain `npm run sketch:fast -- --base origin/entropy/gate` after the last commit

**Risks.**
- Overlap with G48 (LEAD-359 L25 wiring plus LEAD-353 receipts) at the file level: both edit lintSketch in scripts/sketch-lint.mjs and append tests to scripts/sketch-lint.test.mjs, and G48 may touch BASELINE_RULES if it widens L25. Expect a small textual conflict. Land G48 first, then G49 merges the gate tip and reruns --write-baseline. They can run in parallel only if the Gate accepts resolving that conflict while stacking.
- No file overlap with T29, T30, G47, D13, C24, G50, T25 or C22, since G49 changes only scripts/. But the baseline names combat.gd:_hp_of (C22's file) and parts.gd/build.gd (build files C24 may touch). If C22 or C24 deletes or renames a listed forwarder, whichever unit lands second gets a 'no longer offends' finding and must drop that key. The Gate should rerun `npm run sketch:lint` after stacking each of them.
- Argument matching is textual. A forward that renames a parameter at the call (`return X.f(a_copy)`) or passes a default explicitly is not flagged. That is acceptable: such a function is not a pure copy.
- The receiver set is file-local preload aliases plus class_names from src and tools. A forward through `load()` inside the body, or through a const re-export of a script (`const P := Other.Script`), is not seen.
- Rule 5: the new function and tests add no comments. The rule's reasoning lives in its message text and the test name.

**Not settled.**
- Whether the Gate wants L26 to also flag public instance forwards. Only warden_ring.crack_backing is a real copy among the 20 found. Unflagged is recommended.
- Whether LEAD-28 should be reopened to retire stage_defs.gd's 16 interface statics by making AlphaDefs the default ctx.stages. Until then they sit in the L26 list as permanent entries, labelled as such in the PR text.
- I did not confirm C24's exact file list (it is being scoped this round). The overlap claim rests on LEAD-167 naming src/combat/micro_mutations.gd and grapple_mutations.gd, which only the later delete unit would touch.
- I did not run Godot; nothing needed it. I did not run the real sketch-lint on the scratch tree. The 33 count comes from the scratch reimplementation, which uses the same comment stripping and logical-line joining as sketch-lint.mjs but not its triple-quote handling. The writer's --write-baseline output is the authority and should print 33.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- scripts/sketch-lint.test.mjs:725-748. The test 'applyBaseline ... baselineFrom' deep-equals baselineFrom(findings) against an object that lists every BASELINE_RULES key (L1 ... L24, W1 ... S8). Adding L26 to BASELINE_RULES makes baselineFrom return an extra `L26: []`, so this test fails if the writer follows the plan as written. It needs one added line, `L26: []`, which does not weaken the test. `grep -n -w L24 scripts/sketch-lint.test.mjs` shows line 746 is the only place that lists every rule. The test at line 751 (each keyOf has a filesOf) is already satisfied by the planned spec.
- scripts/deep-sweep.mjs already has a forwarding detector that the scope never mentions: D1 'Pass-through wrappers'. Its passThroughs(parseFuncs(text)) at lines 30-107 flags a new public function in src whose one-line body passes its own parameters to any dotted call. scripts/sketch-fast.mjs:1593-1640 runs it on every branch, but only as advice that sketch-fast prints, and project-guide/handoff/DEEP-SWEEP.md:23 documents it. D1 only reports, only sees changed lines, skips names that start with an underscore (so it misses _row, _hp_of, _pay and _within) and accepts any receiver. That is why the 17 copies got through. The brief and the PR must name D1 and say why L26 is a separate blocking rule. The writer should not delete or edit deep-sweep.mjs, because its tests and sketch-fast's receipt parse its output.

**Claims in the scope that are wrong.**
- The 'done' line says that adding a key to the baseline 'fails --base with a BASELINE growth finding'. On G49's own branch that is false. baselineGrowth (sketch-lint.mjs:707-778) runs `if (!Object.hasOwn(before, rule)) continue;`, and origin/entropy/gate has no L26 list, so `node scripts/sketch-lint.mjs --sketch core-loop --base origin/entropy/gate` will not flag a planted extra key until L26 is on the base. The pre-push hook's growth check uses the same function (pre-push.mjs:417). This check holds only inside the planned unit test, which calls baselineGrowth({L26: ...}, {L26: [...]}) directly. The same skip is what allows G49 to add a brand-new list at all, despite the template brief's 'baseline only shrinks' line.
- The live-tree test 'closes the wiring gap LEAD-359 reports for L25' is wrong. It proves that lintSketch calls L26 and says nothing about L25 or L17. LEAD-359 stays G48's job.
- The 33 count and the key list are correct. An independent scratch detector, written from the brief's stated shape on top of sketch-lint's own scanGdLine, stripComment and logicalLines, printed exactly the same 33 keys in 13 files at 0367db836. That detector is at /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g49chk/bin/det.mjs.

**Overlap with the unit in flight.**
- T25 and C22 own none of G49's files. T25 owns scripts/sketch-fast.mjs, which G49 must not touch. That includes not wiring L26 into sketch-fast's deep-sweep receipt. C22 owns combat.gd. combat.gd:_hp_of (line 1058, `return DamageDoor.hp_of(enemy)`) is one of the 33 baseline keys. C22's brief (r57-c22.md) does not name _hp_of, but if C22 deletes or renames it, the unit that lands second gets a 'no longer offends' finding and must drop that key.
- G48 (LEAD-359, the fixture sketch for lintSketch, and LEAD-353 receipts) edits lintSketch and scripts/sketch-lint.test.mjs, and possibly BASELINE_RULES. Expect a textual conflict. Land G48 first.
- G47 (LEAD-355): one fix the lead offers is a scan for `SourceScan.<call>(self` against files that define no check. If G47 adds that scan as a sketch-lint rule, it will also reach for the next free id, L26, and edit the same three files. The Gate must give L26 to exactly one unit and tell the other to use L27.
- G50 (widget builders above src/core, LEAD-163 and LEAD-173) moves functions between scripts. If G49 lands first, L26 blocks a forwarding copy that G50 leaves behind, which is the point of the rule. If G50 lands first and leaves one behind, --write-baseline would quietly list it. Land G49 before G50 and C24 where possible.
- C24 (LEAD-167 'test-only members in build'). Build.resolve (build.gd:345) has no code callers; `git grep -P 'Build\.resolve\(|build\.resolve\('` finds one hit, in SEAMS.md. That makes it a natural C24 deletion, which would turn one L26 key stale. Whichever unit lands second drops the key. The Gate should rerun `npm run sketch:lint` after stacking each one.
- T29, T30 and D13 do not overlap at the file level, because L26 does not read tests/ or the design pages.

**The plan the check recommends.** Keep the scout's plan: one lintL26 in scripts/sketch-lint.mjs built on the file's existing logicalLines, one BASELINE_RULES entry of shape keys with keyOf and filesOf, the 33-key list, a planted-text test and a live-tree test, and no .gd change. Add these four amendments:
(1) In the same commit, add `L26: []` to the full-object deep-equal at sketch-lint.test.mjs:746.
(2) Rewrite the 'done' line so the growth check comes from the unit test calling baselineGrowth, not from the CLI --base run. On this branch the CLI run must simply pass, because the base has no L26.
(3) The PR text names deep-sweep's D1 and explains the split. D1 is advisory, wide, public-only and diff-only. L26 is blocking, narrow (static or private, same name, script receiver, same arguments in order) and runs on the whole tree.
(4) Do not reuse deep-sweep's parseFuncs. It strips `#` without regard to strings, joins signatures but not call lines, and would pull a sweep script into the lint. Writing about 40 lines on top of logicalLines is the smaller and sounder choice.
The scout's 'leave' list stands: no deletion of the 17 copies in this unit, stage_defs stays with LEAD-28, no public-instance widening, and no const re-exports. Optionally add one clause to DEEP-SWEEP.md line 23 saying that sketch-lint L26 blocks the static or private same-name case. That page is not in dated-records.json, but nothing else needs the edit, so leaving it out is fine.

**What the brief must carry.**
- Update the deep-equal of baselineFrom(findings) at scripts/sketch-lint.test.mjs:725-748 with `L26: []`. This is the only test that lists every BASELINE_RULES key.
- Adding a brand-new L26 list is allowed. baselineGrowth skips a rule its base lacks (sketch-lint.mjs:724), so --base and the pre-push growth check pass. This overrides the template line 'sketch-lint.baseline.json only shrinks' for this one new list. Fix the 'done' criterion so it does not expect a CLI --base failure on this branch.
- Name scripts/deep-sweep.mjs D1 (passThroughs, run through sketch-fast and described in DEEP-SWEEP.md:23) in the PR and say why L26 is different. Do not edit deep-sweep.mjs, deep-sweep.test.mjs or scripts/sketch-fast.mjs, which T25 owns.
- The rule id L26 is reserved for G49. If G47 or G48 also adds a sketch-lint rule this round, it takes L27. If the Gate stacks G48 first, merge the gate tip and rerun --write-baseline. After stacking C22, C24 or G50, rerun `npm run sketch:lint` and drop any key that no longer offends (combat.gd:_hp_of, build.gd:resolve, parts.gd's four forwards).
- Push the L26 findings only after toolFiles is built (it is declared after the words block in lintSketch), inside `if (sketch === "core-loop")`, with the input `[...srcFiles, ...toolFiles.filter((f) => f.path.endsWith('.gd'))]`.
- Write the planted-text test with no comments (STRUCTURE-SWEEP writer rule 5). Its name and the message text carry the reason.
- Record the cross-check in the PR. An independent scratch detector gave the same 33 keys. Of those, 17 are real copies and 16 are stage_defs interface statics: StageDefs is passed as a value at context.gd:46, terrain.gd:76 and music_rows.gd:167/193/197, which `git grep -P '(=|:=|\(|,)\s*(StageDefs|DefaultStages|Stage)\s*(\)|,|$)'` shows as 5 sites.
- For the later delete unit, the checks that pin forwarders themselves are ui_owners_case.gd:39 (OddsReadout.odds_for) and camp_scrapbook_test.gd:80/121 (CampLines.is_won). The has_method('has_micro_mutation' / 'micro_mutation') strings in micro_mutations.gd:69/77 and orbital_satellites.gd:269 target ItemEffects' instance methods (item_effects.gd:186/190), not Parts' statics, so they do not block deleting the Parts forwards.
