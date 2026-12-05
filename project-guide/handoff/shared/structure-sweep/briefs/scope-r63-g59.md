# Scope of unit G59, round 63

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G59: The batch driver's script-kind read survives a trailing space or comment, and the skip it feeds is pinned (lead LEAD-379)

**Why.** I confirmed both gaps in LEAD-379 at fa8e6dcb1, using node on a scratch copy. Gap 1: Node decides whether a test can run in a warm batch with `batchableText(codeOf(source))` in scripts/lib/godot-test-runner.mjs:168-179. That reads the first code line after comments are blanked and the line is trimmed, so `extends SceneTree # note` and `extends SceneTree ` both read as batchable (checked: true, true). The driver does its swap with `(?m)^extends\s+SceneTree\r?$` (sketches/core-loop/tools/test_batch_driver.gd:113, used at :167). That pattern misses both lines, so the shim is never swapped in. `quit(` is still rewritten to `_batch_quit(`, which only test_batch_shim.gd:8 defines, so `script.reload()` fails and the test exits 70. Solo it would pass. G52's `runsAsBefore` (scripts/sketch-fast.mjs:555) would also skip an edit that only adds such a comment, because the lines, tokens and batchableText all match the base. Gap 2: `classify` (scripts/lib/comment-lines.mjs, about line 258) returns quirk for a line under an unpunctuated whole-line `# quirk:` before it checks MACHINE_PREFIXES. So in `# quirk: Godot reads the header first\n# smoke: timeout=300s\nextends SceneTree`, the smoke line is classed quirk and `codeOf` blanks it. A head with timeout=300s and a base with 200s then both read 180000 ms, and runsAsBefore skips a real runner change. With the order swapped they read 300000 and 200000. No file in the tree has either shape today. Each fix is one line, and each gets a test that fails on the tip.

**Files it would change.**
- sketches/core-loop/tools/test_batch_driver.gd
- sketches/core-loop/tests/test_batch_reset_test.gd
- scripts/lib/comment-lines.mjs
- scripts/lib/comment-lines.test.mjs
- scripts/sketch-fast.test.mjs

**Searches it ran.**
- git grep -n -P 'extends_line|extends\\s\+SceneTree|SceneTree\\r' fa8e6dcb1 -- sketches/core-loop scripts -> 2 hits, both in tools/test_batch_driver.gd (113 regex, 167 the swap); the regex has no other reader
- git grep -n -P 'SceneTree|batchable|isSceneTree|extends' fa8e6dcb1 -- scripts/sketch-fast.mjs scripts/lib/ -> one decider: godot-test-runner.mjs:168 batchableText and :177 batchable. sketch-fast.mjs uses them at 565 (runsAsBefore), 657 (commentReaders report) and 2225 (canBatch); RES_EXTENDS/INNER_CLASS at 107-108 are a different fact (res:// extends)
- git grep -n -P 'batchable' fa8e6dcb1 -- scripts/sketch-smoke.mjs -> imports the same batchable (18, 80, 586); no third decider
- git grep -n -P 'test_batch_driver|extends_line|SHIM_EXTENDS|test_batch_shim' fa8e6dcb1 -- . (no md) -> driver, tools/test_batch.gd, tests/test_batch_reset_test.gd, buff_ledger_test.gd, dev_boundaries_owners_test.gd (reads the driver source but not the regex), and sketch-lint L14/L21 (_reset only); nothing pins the regex text
- git grep -n -P '^\s*extends SceneTree\s*\S' fa8e6dcb1 -- sketches/core-loop -> 0 hits (no trailing comment or space after the header today)
- git grep -c -P '^extends SceneTree$' fa8e6dcb1 -- sketches/core-loop/tests | wc -l -> 1486 files with the exact header
- git grep -n -P 'readComments|codeOf\b|MACHINE_PREFIXES' fa8e6dcb1 -- scripts (non-test, outside comment-lines.mjs) -> 3 consumers: godot-test-runner.mjs:178, sketch-fast.mjs:371 (codeOfFile), strip-comments.mjs:122
- git grep -n -P 'quirk' fa8e6dcb1 -- scripts/lib/comment-lines.test.mjs scripts/strip-comments.test.mjs scripts/sketch-fast.test.mjs -> 25 hits, all in comment-lines.test.mjs (tests at 144, 176, 277, 375); none puts a machine line under a quirk
- git grep -n -P 'batchableText|batchable\(|code_unchanged|...' fa8e6dcb1 -- scripts/*.test.mjs ... -> batchable cases at sketch-fast.test.mjs:1804-1823 and sketch-smoke.test.mjs:1936-1940; the G52 skip is tested at sketch-fast.test.mjs:1432 ('a changed test whose code and runner reads match the base is not run for itself...')
- Scratch census (node on git archive of all 2686 .gd/.gdshader/.gdshaderinc/.mjs paths, 2657 judged, 0 refused): with classify checking MACHINE_PREFIXES before the quirk continuation, 0 comments in 0 files change class
- Scratch run of scripts/lib/comment-lines.test.mjs with the swap applied: 20 of 23 pass; the 3 failures are the git-dependent tests (no .git in a scratch archive), not the swap

**Parts.**
- **Driver reads the runner's header (gap 1).** sketches/core-loop/tools/test_batch_driver.gd:113: replace `RegEx.create_from_string("(?m)^extends\\s+SceneTree\\r?$")` with `RegEx.create_from_string("(?m)^extends SceneTree(?=[ \\t]*(?:#|$))")`. This matches exactly the lines batchableText accepts at column 0: one literal space like `/^extends SceneTree$/`, then optional blanks and an optional comment. Only the `extends SceneTree` token is replaced, so `extends SceneTree # note` becomes `extends "res://tools/test_batch_shim.gd" # note`, which is valid GDScript. The `\r?` is dropped because a batched source can hold no CR: batchable goes through codeOf, which throws on one (pinned at sketch-fast.test.mjs:1823). `next()` at :167 is unchanged. Godot's RegEx already runs lookarounds in this file (quit_call's `(?<![\\w.])`), so `(?=...)` is safe.
- **Failing case for gap 1 (driver side).** sketches/core-loop/tests/test_batch_reset_test.gd `_run()`, just before `quit(t.verdict())` (about line 631): use the existing `driver` (Driver.new(self, [])) to check, for each of `extends SceneTree`, `extends SceneTree ` and `extends SceneTree # a note` followed by "\n\nfunc _init() -> void:\n\tquit(0)\n", that `driver.extends_line.sub(src, Driver.SHIM_EXTENDS, false).begins_with(Driver.SHIM_EXTENDS)`. On the tip, two of the three fail. `extends_line` and `SHIM_EXTENDS` are already public members, so this widens no interface.
- **Pin the skip for gap 1 (node side).** scripts/sketch-fast.test.mjs, test 'a changed test whose code and runner reads match the base is not run for itself...' (line 1432): add a second skipped base, `head.replace("extends SceneTree\n", "extends SceneTree # the batch swaps this line\n")`. Assert `same` is [rel] and `picked` lacks rel. This already passes on the tip. It records that the skip treats a trailing header comment as the same run, which the driver fix above makes true.
- **Machine comments win over a quirk continuation (gap 2).** scripts/lib/comment-lines.mjs `classify`: keep the QUIRK_TAG check first, since its patterns cannot overlap any machine pattern. Then do the MACHINE_PREFIXES lookup and `if (row) return { class: "machine", reader: row };`, then the quirk-continuation check, then `return { class: "other" };`. The old ternary return goes. Scratch census: no class changes in any of the 2657 judged files.
- **Failing cases for gap 2.** scripts/lib/comment-lines.test.mjs, test '# smoke: header counts only where the runner reads it...' (about line 213): add source `# quirk: Godot reads the header first\n# smoke: solo\nextends SceneTree\n` and assert the `# smoke: solo` comment's class is "machine" and `isSolo(codeOf(source, ".gd"))` is true. On the tip it reads quirk and false. scripts/sketch-fast.test.mjs, same skip test: add one kept case with its own head `# quirk: Godot reads the header first\n# smoke: timeout=300s\nextends SceneTree\n\nfunc _init() -> void:\n\tquit(0)\n` and a base with timeout=200s, built through `files({...})` like `against`. Assert `picked.get(rel).why === "changed"` and `same` is []. On the tip it is skipped: both texts read 180000 ms, checked on scratch.

**Left, with reasons.**
- Leading whitespace before `extends SceneTree`: batchable accepts `\textends SceneTree` (sketch-fast.test.mjs:1816 pins it true), while the driver stays anchored at column 0. No file has the shape. Matching it in the driver would strip the indent, and the batch could then pass a file the solo run rejects. Leave it.
- Two spaces or a tab between `extends` and `SceneTree`: the runner does not batch these (sketch-fast.test.mjs:1459 keeps such a change picked), so the driver never sees them. The new single-space pattern matches the runner exactly. Nothing more to do.
- Moving the swap into a new driver function such as shimmed(source) for the test to call: this widens the interface to save no code. The test reads the existing public `extends_line`. Leave it.
- One shared owner across languages: the driver is GDScript and runs the raw file, so it cannot call batchableText. The owner of the fact stays batchableText. The driver's pattern is aligned to it and pinned by the Godot test, and the skip is pinned by the node test.

**Done looks like.** The driver's extends_line swaps `extends SceneTree` when a trailing space or comment follows it. classify checks machine prefixes before quirk continuation. New checks in test_batch_reset_test.gd (2 of 3 header cases), comment-lines.test.mjs (smoke under quirk) and sketch-fast.test.mjs (smoke change under quirk is picked) fail on fa8e6dcb1 and pass on the branch. The sketch-fast skip test also pins that a trailing header comment is still skipped. No comment is added, no existing assertion is loosened, and no file outside the five listed is touched. Focused tests, the strip-comments test, and `npm run sketch:fast -- --base <stage>` are green.

**Focused tests.**
- node --test scripts/lib/comment-lines.test.mjs scripts/sketch-fast.test.mjs scripts/strip-comments.test.mjs scripts/sketch-smoke.test.mjs
- node scripts/ci/node-tests.mjs --shuffle (the node tests named above must pass shuffled)
- npm run sketch:fast -- --base <stage> --test res://tests/test_batch_reset_test.gd --test res://tests/buff_ledger_test.gd --base-check (both preload the driver; batch every test into one call)
- npm run sketch:fast -- --base <stage> (plain run, started alongside the --test call)
- npm run sketch:lint (L14/L21 read the driver; _reset is unchanged)

**Risks.**
- The new regex runs on every batched test (about 1486 have the exact header). If Godot's PCRE2 build rejected the lookahead, every batch would fall back to exit 70. This is low risk: the file already uses a lookbehind. test_batch_reset_test and any warm batch in sketch:fast would show it at once.
- Reordering classify changes what codeOf keeps. The census found 0 changes over 2657 files, and the T37 to T39 comment-strip units read the same classifier, so their strips are the same in either landing order. A quirk block added later that continues into a `# lint:`, `# fast-lane sources:` or `# --- ` line would now be machine and kept, which is the intended behaviour.
- test_batch_reset_test.gd is a long solo Godot test. Each extra check adds microseconds, but a slot wait under load is possible (see memory: random guard near cap); rerun alone before calling a red.

**Not settled.**
- Whether Godot 4.7.2 accepts an indented top-level `\textends SceneTree` in a solo run. I settled this by reasoning, not by running Godot (left out of scope above).
- I did not run the new GDScript regex in Godot. That it compiles and matches the three header lines rests on PCRE2 semantics and the existing lookbehind in the same file. The writer's Godot run settles it.
- Overlap: none at the file level. T37, T38 and T39 own top-level tests d*, f*, g*, h*, j* and k*; test_batch_reset_test.gd starts with t. C30 owns rogue-id tests. G60 owns check:agents. In-flight D17, T35, B14 and T36 own none of the five files. G59 shares only the comment classifier's behaviour with T37 to T39, and the census shows no change, so neither has to land first. If one must, land G59 first so their strips run on the final classifier.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- (none)

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** The scope holds, and I found no plan that leaves less code. Both fixes are one-line reorders or rewrites in the files that own the fact.

**Searches I re-ran at fa8e6dcb1**
- `git grep -n -P 'test_batch\.gd|test_batch_driver|test_batch_shim'` over all non-.md files. Outside pool.tsv, the hits are:
  - godot-test-runner.mjs:273
  - sketch-lint.mjs: 763, 1240, 1327, 1336, 2327 (all about _reset, L14 and L21)
  - sketch-lint.test.mjs: 7 hits
  - sketch-smoke.mjs:568
  - sketch-smoke.test.mjs: 4 hits, in a fake driver that does not copy the regex
  - buff_ledger_test.gd, dev_boundaries_owners_test.gd:81 (reads the driver source for other checks only), test_batch_reset_test.gd and tools/test_batch.gd
  - Nothing pins the extends_line text.
- `git grep -n -P 'SCRAPKEEP_TEST_BATCH'`: the only feeder is godot-test-runner.mjs:275.
- `git grep -n -P 'canBatch|batchable\('` outside the tests: both callers gate on batchable(). They are sketch-smoke.mjs:586 and sketch-fast.mjs:2225; sketch-fast.mjs:657 is the comment-readers report. So the driver only ever sees files batchableText accepted.
- `git grep -n -P 'comment-lines|readComments|codeOf\b|judgedKind'` outside the tests: 3 readers, godot-test-runner.mjs:178, sketch-fast.mjs:371 and strip-comments.mjs:122.
- No live page or `dated-records.json` entry describes the classify order; CONTRIBUTING.md:75 states only the rule.
- No file in the plan is on a dated-records list.

**Godot, run with HOME set to a scratch folder** (4.7.2, headless, one `-s` probe script)
- Old regex vs new `(?m)^extends SceneTree(?=[ \t]*(?:#|$))`:

| Header line | Old swaps | New swaps |
|---|---|---|
| `extends SceneTree` | yes | yes |
| `extends SceneTree ` | no | yes |
| `extends SceneTree # a note` | no | yes |
| `extends SceneTree<tab>` | no | yes |
| `extends SceneTreeX` | no | no |
| `extends  SceneTree` (two spaces) | yes | no |

- Every swapped line reloads OK: GDScript.reload() returns 0.
- Two spaces is the only case that loses its swap. It is never batched, because batchableText needs one space, and sketch-fast.test.mjs:1459 pins that.
- An indented `\textends SceneTree` fails to parse in Godot ("Unexpected Indent", reload 43). The batch and the solo run fail the same way, which settles the scout's first unsettled item.
- The scout's second unsettled item (regex not run in Godot) is now settled: the lookahead compiles and matches.

**Node, on a scratch archive of `scripts` and `sketches/core-loop`**
- Census with the classify reorder: 2631 files judged, 0 comment classes change. The scout counted 2657 on a wider archive.
- On the tip, `selectTests` skips each of these as "same": a trailing comment on the header, a trailing space on the header, and `# quirk:` + `# smoke: timeout=300s` vs `200s`.
- On the tip, `batchable(source)` is true for `# quirk: Godot reads the header first\n# smoke: solo\nextends SceneTree\n`. A test meant to run alone would be batched today. This is a third effect of gap 2 that the scout did not name, and the fix covers it.
- No top-level test has a `# quirk:` line in its first 6 lines. Only src/tools files and tests/support/teardown_noise.gd do. So the T37–T39 strips cannot create a quirk-then-smoke pair, and landing order does not matter.

**What the brief must carry.**
- Godot is already settled; quote it so the writer need not re-probe. Probe at fa8e6dcb1 with Godot 4.7.2, a scratch HOME and headless. The pattern `(?m)^extends SceneTree(?=[ \t]*(?:#|$))` compiles. It swaps `extends SceneTree`, `extends SceneTree `, `extends SceneTree # a note` and `extends SceneTree<tab>`, and every swapped text reloads OK. It does not swap `extends SceneTreeX`. It no longer swaps `extends  SceneTree` with two spaces, which batchableText never batches (sketch-fast.test.mjs:1459). An indented header fails to parse in Godot either way.
- In test_batch_reset_test.gd, also assert that the swapped text reloads. Use the real shim: set `GDScript.new()` with `source_code` = `driver.extends_line.sub(src, Driver.SHIM_EXTENDS, false)` and check that `reload() == OK`. That pins the exit-70 failure itself, not only the regex match. Add the trailing-tab header as a fourth case, since batchableText trims a tab too.
- Keep the new GDScript strings free of anything BATCH_SOLO matches: get_ticks_, warm, hitch, cold, change_scene, take_over_path, OS.execute and the rest. Otherwise test_batch_reset_test's own batching changes. Write any `quit(` inside a string only after a word character, such as `\tquit(0)`, so the driver's quit_call rewrite never touches it.
- For the gap-2 case in comment-lines.test.mjs, assert `batchable(source, "x") === false`, imported from ./godot-test-runner.mjs. You can also assert `isSolo(codeOf(source, ".gd"))`. On the tip, a `# smoke: solo` under an unpunctuated `# quirk:` line is batched (batchable returns true), which is a real effect of the gap and not only a skip.
- In sketch-fast.test.mjs, the kept quirk case needs its own index: `files(tree(quirkHead))` and its own `selectTests` call. The test's `against()` helper is bound to `head`'s index and cannot be reused.
- Census to quote: the classify reorder changes 0 comment classes in 2631 judged files (scratch archive of scripts and sketches/core-loop). No top-level test has a `# quirk:` line in its first 6 lines, so T37, T38 and T39 do not overlap with G59 and landing order does not matter.
- Changing tools/test_batch_driver.gd turns on sketch:fast's tools folder guards, so the plain run is larger. Start it at the same time as the single `--test` call, and set `--base-check` on that call. Do not touch the existing `# W46-T1:` comment in test_batch_reset_test.gd: no candidate this round owns the t* tests' comments.
