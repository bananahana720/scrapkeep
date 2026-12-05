# Scope of unit G57, round 62

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G57: The lint's L3 scripts scan reads every script that passes game flags, not only those with the text --flags (LEAD-384)

**Why.** I measured the widening on the tip and it finds no misspelled game flag. Every row it would raise is a false alarm that a line-by-line regex cannot avoid without adding a layer.

**How L3 works today.** `lintSketch` in `scripts/sketch-lint.mjs` (lines 2400-2407) sends scripts to `lintL3` only when `launchesGame = /--flags/` (line 52) matches their text. Two scripts pass that test: `scripts/sketch-smoke.mjs` and `scripts/sketch-smoke.test.mjs`. `lintL3` (lines 141-198) reports any `--x=` literal on a code line unless `x` is either:
- a FLAGS name in tuning.gd (31 names), or
- "owned": some admitted file has `"x"` in it, or parses `x` with begins_with, startsWith or similar.

It also checks `.option`/`.f`/`.set_value` tuning keys.

**What I ran.** On a scratch copy of the tip (git archive of `scripts/` and `sketches/core-loop/{src,tests,tools}`), I imported `lintL3` and `parseTuning` and ran L3 under five admission tests for `scripts/`:
- **Today, `/--flags/`:** 2 scripts, 2 rows. These are the two baseline rows, `tests/tuning_flags_test.gd:57` and `tools/coordinator/lab_capture.sh:15`.
- **Every script (drop the filter):** 186 scripts, 48 rows, so 46 new rows in 24 files, with 18 distinct names.
- **The `"--"` separator token:** 59 scripts, 32 new rows. It also admits git pathspec separators, for example `gate/shard.mjs:518` and `import-stamp.mjs:44`.
- **`/GODOT_BIN/`:** 34 scripts, 27 new rows.
- **Scripts that run the Godot binary, `/godot-home\.mjs|resolveGodotBinary/`:** 26 scripts, 16 new rows.

**Every new row is a false alarm.** None is a real unknown game flag. Taking the Godot-binary test (16 rows):
- **14 rows are arguments to git, cp or codesign:**
  - `--untracked-files=` at `gate/shard.mjs` 515 and 518, `import-stamp.mjs:44`, `sketch-export-mac.mjs:286` and `sketch-export.mjs:842`
  - `--path-format=` at `sketch-export-mac.mjs:278`, `sketch-export.mjs:627` and `worktree-sandbox.mjs:567`
  - `--src-prefix=` and `--dst-prefix=` at `sketch-fast.mjs` 585 and 586
  - `--diff-filter=` at `sketch-fast.mjs:1604`
  - `--reflink=` at `gate/pc.mjs:698` and `sketch-fast.mjs:1008`
  - `--preserve-metadata=` at `sketch-export-mac.mjs:294`
- **2 rows are real game flags that L3 does not know:** `--frame-log-warmup=` and `--frame-log-seconds=` at `frametime-check.mjs` 158 and 159. The game reads them through constants in `src/core/frame_log.gd` lines 9-10, and L3 never reads `src/`.

The full scan adds more of the same kinds:
- arguments to node: `--test-name-pattern=` 3, `--input-type=` 3
- more git arguments: `--pretty=`, `--unified=`, `--diff-filter=`
- the scripts' own options, parsed by `key === "--x"`, a shape L3's parse check does not recognize: `--appimage=` 4, `--carry-from=`, `--snag-receipt=` 2
- an option of the Godot engine itself rather than the game: `--display-driver=`, in a test
- `--filter=` 2 in `dated-records.test.mjs`
- the two frame-log flags again, 3 rows each

**Why no whole slice exists.**
- Seven of the 14 tool rows (`shard.mjs:518`, `sketch-export-mac.mjs` 278 and 294, `sketch-export.mjs` 627 and 842, `sketch-fast.mjs` 585 and 586) sit inside multi-line git or codesign calls. A rule that skips lines naming git or cp misses them.
- Rewriting those literals is not possible. Git accepts `--path-format` only with `=`, and an option with an optional value like `--untracked-files` must be attached. Changing tool code to dodge a lint would be wrong anyway.
- A list of foreign tool options would be a new layer.
- Baselining is file-level ("keys" shape), so it would switch off L3 for exactly the launcher scripts the widening is meant to cover.
- The separator approach is not enough: game flags built before the `"--"` element would be missed. Examples are `frametime-check.mjs` 157-159, `dev-console.mjs` 225-234, `pacing-check.mjs` 313-321 and `challenge/lib.mjs` 126-211.

**What the widening would buy.** The 24 Godot-binary scripts other than `sketch-smoke` hold 133 `--x=` literals (62 distinct), and the 117 that pass today would gain a typo check. That is preventive only, and the cost is three new moving parts: an admission test, a known-flag set read from `src/`, and a rule that ignores tool arguments. That is more than this lead's value, so I recommend closing LEAD-384 with these numbers.

**Overlap.** None at the file level. `scripts/sketch-lint.mjs`, `scripts/sketch-lint.test.mjs` and `scripts/sketch-lint.baseline.json` belong to no in-flight unit (C28, C29) and to no other round-62 candidate:
- D17 touches design pages and the PLATE_TILE_M constant
- G58 touches the agent check (check-agents) and `.claude/settings.json`
- T36 touches `tests/presentation_random_guard_test.gd`
- B14 touches combat and build code

Nothing needs to land first.

**Files it would change.**
- (none)

**Searches it ran.**
- git show 959251c55:project-guide/handoff/shared/structure-sweep/pool.tsv | grep LEAD-384 -> 1 row (open, kind G, risk low)
- git grep -n -P 'launchesGame|L3' 959251c55 -- scripts/sketch-lint.mjs scripts/sketch-lint.test.mjs scripts/sketch-lint.baseline.json -> launchesGame at sketch-lint.mjs:52 and :2404; lintL3 at :141; baseline L3 has 2 entries; fixture test at sketch-lint.test.mjs:2529
- git grep -l -P -- '--flags' 959251c55 -- 'scripts/*.mjs' ... -> 4 files (sketch-lint.mjs and its test, which lintSelf excludes; sketch-smoke.mjs; sketch-smoke.test.mjs)
- git ls-tree -r --name-only 959251c55 -- scripts | grep -P '\.(gd|mjs|js|sh|py)$' | wc -l -> 188 (186 after lintSelf)
- git grep -l -P -- '--[a-z][a-z0-9-]*=' 959251c55 -- scripts (source extensions) -> 73 files
- git grep -l -P 'godot-home\.mjs|resolveGodotBinary' 959251c55 -- scripts -> 26 files (24 besides sketch-lint and sketch-smoke)
- git grep -h -o -P -e '--[a-z][a-z0-9-]*=' 959251c55 -- <those 24 files> -> 133 literals, 62 distinct
- git show 959251c55:sketches/core-loop/src/movement/tuning.gd: FLAGS table -> 31 names
- git grep -l -P -- 'frame-log-warmup' 959251c55 -- sketches/core-loop scripts -> frametime-check.mjs, its test, src/core/frame_log.gd (constants at lines 9-10 that L3 never reads)
- git grep -h -o -P '"--[a-z][a-z0-9-]*=' 959251c55 -- 'sketches/core-loop/src/*.gd' | sort -u -> 23 flag literals in src
- Scratch run of lintL3 (node probe in scratchpad/g57/probe/l3.mjs) under five admission tests -> 2 / 48 / 32 new / 27 new / 16 new rows (today / every script / separator / GODOT_BIN / Godot binary)

**Parts.**
- **Widen launchesGame (scripts/sketch-lint.mjs:52, used at :2404).** Leave. Every candidate test admits git, cp, codesign or node arguments that L3 reports as unknown flags: 16 new rows with the Godot-binary test, 46 with every script, and none of them is a real unknown game flag.
- **Known-flag set from src (lintL3 owned/parsed).** Leave. It would remove only the two frame-log rows (frame_log.gd constants), and only matters if the scan is widened.
- **Rule that ignores tool arguments in scripts.** Leave. Seven of the 14 tool rows sit in multi-line git or codesign calls, so a line rule misses them, and a list of foreign tool options would be a new layer.
- **Fixture plant in scripts/sketch-lint.test.mjs:2529 and baseline.** No change. With no widening there is no new shape to plant. The baseline would gain nothing; under a widening it would gain 8 file keys (Godot-binary test) or 24 (every script), and those keys would switch L3 off for the very scripts the widening is meant to cover.
- **Pool record.** The Gate closes LEAD-384 with the numbers above: zero real unknown flags on the tip; widening needs a way to tell tool arguments from game arguments, which a line scan cannot do without a tool list.

**Left, with reasons.**
- scripts/sketch-lint.mjs launchesGame = /--flags/ and the scripts filter at :2400-2406 stay as G56 left them
- scripts/sketch-lint.baseline.json L3 keeps its 2 entries (tuning_flags_test.gd, lab_capture.sh)
- scripts/sketch-lint.test.mjs fixture at :2529 stays as it is (launch.mjs, other.mjs and the two lintSelf plants)
- The tool arguments in shard.mjs, import-stamp.mjs, sketch-export(-mac).mjs, sketch-fast.mjs, pc.mjs and worktree-sandbox.mjs stay; rewriting them is not possible (git needs --path-format=, and --untracked-files takes its value attached) and would bend tool code to fit a lint

**Done looks like.** No code unit. Done means the Gate records LEAD-384 in pool.tsv as checked and closed, with this finding: across 186 scripts a wider L3 scan raises 46 rows (16 with the Godot-binary test) and every one is a tool argument, a script's own option, or a frame-log game flag that L3's known set does not hold. No real unknown game flag exists on 959251c55.

**Focused tests.**
- None for a closed lead. If the Gate overrules and builds a widening: node --test scripts/sketch-lint.test.mjs, plus npm run sketch:lint showing zero new L3 rows on the tip

**Risks.**
- If the Gate builds the Godot-binary widening anyway, it needs a src known-flag set and a statement-level rule for tool arguments, or 16 new rows land; baselining them would switch L3 off for 8 launcher files
- Adding scripts to lintL3's files also widens the 'owned' needle set (any "name" in any admitted file), which could silence a real row. On the tip both baseline rows survive the every-script scan, but the effect is loose by design

**Not settled.**
- Not settled: whether the Gate values the preventive typo check on 117 passing launcher literals enough to accept a list of foreign tool options as a new layer; that is a judgement call, and this scope recommends against it
- Not checked: .sh and .py files under scripts/ one by one. They were in the every-script run and raised no rows of their own
- Not run: Godot. Not needed, since every question was settled by reading and by the node scratch run

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Minor overclaim: the scope says rewriting the tool literals "is not possible". That holds for `--path-format=`, `--untracked-files=` and `cp --reflink=`, whose values are optional or must be attached. `--diff-filter=A`, `--src-prefix=a/` and `--dst-prefix=b/` take required values, so git also accepts them split. The conclusion still holds, because bending tool code to fit a lint is wrong, but the reason is "should not", not "cannot", for those three.
- Small line drift: the scripts filter in lintSketch sits at sketch-lint.mjs:2398-2405 (`flagFiles` with `launchesGame.test` at :2404), not 2400-2407. Immaterial.
- Count nuance: `git grep -l 'godot-home\.mjs|resolveGodotBinary'` gives 26 files. Leaving out only `sketch-smoke.mjs` gives 25, which includes `sketch-smoke.test.mjs`, so 24 means both smoke files are left out. The literal counts shift to 147 total and 63 distinct when `sketch-smoke.test.mjs` is kept. Immaterial to the verdict.
- "Records LEAD-384 as checked and closed": pool.tsv has no `checked` status. The values are `closed`, `landed`, `open`, `in flight` and `waits on Andrew`. Earlier closed leads (LEAD-335, LEAD-339) use status `closed`, an empty unit column, and a finding that ends "Closed on <date> by the round N scope: ...".

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** The scope's plan stands: no code unit, and LEAD-384 is closed with the numbers. I tried one extra slice that adds no new layer, and it fails as well. It admits a script only if its text holds `--<name>=` for one of the 31 FLAGS names tuning.gd already gives L3, which reuses the existing set. That admits 12 scripts: audio-gate.test, dev-console and its test, frametime-check.test, play.args.test, sketch-appimage and its test, sketch-export-mac, sketch-export and its test, and sketch-smoke and its test. It raises 14 rows, and none is a real typo:\n- 5 tool arguments to git or codesign in sketch-export(-mac).mjs\n- the frame-log flags in frametime-check.test.mjs\n- the test's own `--exe=` and `--warmup=` options\n\nThe `--exe=` and `--warmup=` rows do not show in the every-script run, because another admitted file holds `\"exe\"` and `\"warmup\"`. That confirms the scope's risk: the `owned` needle depends on which files are admitted, so the result of any widening depends on the admitted set. It also leaves out most of the scripts the lead names: play.mjs, frametime-check.mjs, pacing-check.mjs, gate/shard.mjs, challenge/lib.mjs and all 6 redteam files. Several of those build flags with template strings (`--${...}`) that `flagLiteral` cannot read anyway: pacing-check 6 lines, dev-console 7, frametime-check 4. No admission test gives a whole slice with zero false rows, so closing is the least-code outcome.

**What the brief must carry.**
- No writer unit. The Gate's only write is `project-guide/handoff/shared/structure-sweep/pool.tsv`, row LEAD-384: status `closed`, unit column empty, and a finding ending "Closed on <date> by the round 62 scope: ...", following the form of LEAD-335 and LEAD-339. pool.tsv is not in scripts/ci/dated-records.json (`git grep -n -P 'pool\.tsv|STRUCTURE-SWEEP' 959251c55 -- scripts/ci/dated-records.json` gives 0 hits), so it may be edited.
- Numbers for the closing finding, reproduced independently on a scratch archive of 959251c55 by importing lintL3 and parseTuning:
- tests and tools alone: 2 rows, the 2 baseline files
- `/--flags/`: 2 scripts admitted, 0 script rows
- every script: 186 admitted, 46 script rows in 24 files
- the `"--"` separator: 59 admitted, 32 rows in 16 files
- `/GODOT_BIN/`: 34 admitted, 27 rows in 11 files
- the Godot-binary test: 26 admitted, 16 rows in 8 files
- FLAGS-name admission: 12 admitted, 14 rows
No row is a real unknown game flag.
- Say in the finding that the two real game flags L3 does not know, `--frame-log-warmup=` and `--frame-log-seconds=`, are `WARMUP_FLAG` and `SECONDS_FLAG` in `sketches/core-loop/src/core/frame_log.gd` and are read through CliFlags.has_prefix and value_of. That is a shape L3's `parsedFlag` does not match, and src is not in `flagFiles`. If anyone reopens the lead, they need a known-flag set read from src as well as a way to tell tool arguments from game arguments.
- Leave unchanged: scripts/sketch-lint.mjs (`launchesGame` at :52, filter at :2404), scripts/sketch-lint.test.mjs (the fixture at :2529-2596) and scripts/sketch-lint.baseline.json (L3 keeps 2 entries).
