**Why.** `CONTRIBUTING.md` ("Editing conventions") says a comment may stay only for a Godot, OS, driver or hardware quirk the code cannot change, or for a header a tool reads. No check enforces that for .gd files, so every work order repeats "add no code comment". This is the last slice of LEAD-170. The earlier slices stripped `src`, `tools` and the tests. On the gate tip `aeb4f4105`, the judge finds 0 "other" comments and 0 refused files among the 2402 .gd files. `node scripts/sketch-fast.mjs --comment-readers` reports 0 of 1619 tests that read differently once their comments are gone. That mode measured a migration that is now finished, and the picker has read code only (`codeOf`) since G22. LEAD-200, which was about this mode, is folded into LEAD-170.

**The parts, as the check settles them.**

Commit 1, the pin and the rule together (a pin that fails on the base goes in the same commit as the change that makes it pass, so no commit is red). In `scripts/sketch-lint.test.mjs`, import `lintL28` and add one test with four cases:
- `extends Node\n# a stray note\nvar a := 1 # trailing\n` gives exactly `L28 …:2` and `L28 …:3`.
- A file holding a `# smoke: solo` header and a `# quirk: Godot 4.7 drops the first frame` note gives [].
- `""` gives [].
- `var a := "open\n` gives one L28 finding at line 1 whose message names the refusal.

Extend "lintSketch reads every file kind its rules scan" as follows:
- add "L28" to its rules set and to its title ("L28 in src, tests and tools");
- add the fixture file `tests/note_test.gd` holding `# a note\n`;
- add the rows `L28 sketches/fixture/src/pointer.gd:1`, `L28 sketches/fixture/tests/note_test.gd:1` and `L28 sketches/fixture/tools/home.gd:1`. The rows are sorted as strings, so these go after the last L25 row and before `L3 scripts/launch.mjs:1`.

Before you commit, show both tests red on the base: run them against a copy of the base `scripts/sketch-lint.mjs` (with an empty `lintL28` export added so the import loads) and paste the failures into the pull request.

In the same commit, in `scripts/sketch-lint.mjs`, import `readComments` from `./lib/comment-lines.mjs`. Add `export function lintL28(file, text)` beside `lintL25`. It works in three steps:
1. Return [] for `""` before reading any refusal, because the judge refuses an empty file.
2. Turn any other refusal into one finding at line 1.
3. Otherwise give one finding per comment whose `class` is `"other"`, at `comment.line`, with the message: "a comment that is neither a `# quirk:` note nor a header a tool reads; `node scripts/strip-comments.mjs <file>` deletes it".

Call it in `lintSketch`'s `testFiles` and `srcFiles` loops, and in the `toolFiles` loop under `file.path.endsWith(".gd")`. Do not add L28 to `BASELINE_RULES`, and do not touch `scripts/sketch-lint.baseline.json`.

Commit 2, the deletion. In `scripts/sketch-fast.mjs`:
- Delete `commentReaders`, `commentReadersReport` and the `--comment-readers` branch of the CLI, so the CLI ends with `} else main();`.
- Fold `indexOf` into `indexFromFiles`, its only caller left.
- Keep `batchable`, `batchableText`, `codeOf`, `judgedKind`, `namesOf`, `folderGuards` and `sketchFiles`, because each still has other callers.

In `scripts/sketch-fast.test.mjs`, delete the two imports, `COMMENTED` and three tests: "commentReaders shows each name…", "commentReaders fails when…" and "the --comment-readers mode prints…". Keep `GUARD` and `spawnSync`.

The deleted CLI test proved, by a count of tests (exit 1 when that count is above 0), that no test picks differently without its comments. Planted fault: an untracked `sketches/core-loop/tests/zz_planted_test.gd` holding `extends SceneTree\n# res://src/core/achievements.gd\n`.
- On the base, `--comment-readers` must exit 1 with `DIFFERS tests/zz_planted_test.gd`.
- On the branch, `npm run sketch:lint` must exit 1 with only `L28 sketches/core-loop/tests/zz_planted_test.gd:2`.

L28 counts every comment line, which is stricter. Paste both outputs into the pull request, then delete the planted file.

After commit 2, `git grep -n -P -- '--comment-readers|commentReaders|function indexOf\b' HEAD -- scripts/` prints nothing.

Commit 3, the docs. In `CONTRIBUTING.md` ("Editing conventions"), extend the clause ending "deletes the rest" to say that `npm run sketch:lint` (rule L28) fails on any other comment in a sketch `.gd` file, and that `scripts/lib/comment-lines.test.mjs` fails on one in a `.mjs` under `scripts/`.

Leave these alone:
- the sweep records, which belong to the Gate;
- `scripts/strip-comments.mjs`, which is still the fix tool;
- shaders and `tools/budget_audit.mjs`, which are out of LEAD-170.

Say in the pull request that L28, like L17, reads untracked files too.


Call `lintL28` before the `if (sketch !== "core-loop") continue;` line in the srcFiles loop and outside the core-loop guard in the tools loop, so every sketch gets the rule; the fixture test expects rows for the `fixture` sketch. `npm run sketch:lint -- --write-baseline` after a merge must leave `scripts/sketch-lint.baseline.json` byte-identical; L28 has no baseline. In the done item, `indexOf` means only the local `function indexOf(files)` in `sketch-fast.mjs`; other `.indexOf(` calls stay.
