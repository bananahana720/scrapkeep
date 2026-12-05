**Why.** Round 67's reviews found four small holes in two guards (LEAD-414, LEAD-412, LEAD-413). First, `lintL28` in `scripts/sketch-lint.mjs` flags a vendored addon under a sketch's `tools`, but `judgedKind` in `scripts/lib/comment-lines.mjs` skips addons. `lintL28("sketches/core-loop/tools/addons/kit/plugin.gd", "# vendored note\n")` gives 1 finding. Second, `lintSketch` passes with nothing read when `tests` or `tools` is missing, because `walkSync` returns `[]` for a missing folder. Third, `produce()` in `scripts/gate/model-receipts.mjs` runs `git diff --name-only -z <sync> --` with no paths when a coverage page names no `sketches/core-loop/src/` file. In the real repository that diffs every file. Fourth, `citedNames` reads `` `flow.gd` `` as `gd` and `` `Engine.time_scale` `` as `time_scale`. On the probe line `` - `sketches/core-loop/src/core/flow.gd`: `flow.gd`, `Engine.time_scale`, `dead()` `` it returns `[dead, gd, time_scale]`.

**The parts, as the check settles them.** There are three commits, one per lead. Each pin goes in the same commit as its fix. Before you commit, run every pin against the unchanged code and see it fail.

(1) LEAD-414, in `scripts/sketch-lint.mjs`:
- Line 6 imports `judgedKind` beside `readComments`.
- The first line of `lintL28` becomes `if (text === "" || !judgedKind(file)) return [];`.
- In the private `walk()` (line 2310), add `if (!existsSync(directory)) throw new Error(`sketch-lint: ${directory} is missing, so every rule that reads it would check nothing`);` before its return.
- Leave `walkSync` alone. Its six other callers and `scripts/lib/walk.test.mjs` line 55 expect `[]` for a missing folder.
- `--layers` also reaches this throw, through `sources()` on `src`.

Pins in `scripts/sketch-lint.test.mjs`:
- In the L28 test (line 2530), add `assert.deepEqual(lintL28("sketches/core-loop/tools/addons/kit/plugin.gd", "# a vendored note\n"), [])`. The base gives 1 finding.
- Add a new test after line 2562. For each of `tests` and `tools`, build a fresh `mkdtempSync` sketch `fixture` that has the existing fixture's `src/movement/tuning.gd` and only the other folder, holding one `.gd` file. Assert `assert.throws(() => lintSketch("fixture", tmp), /fixture[\\/]tests is missing/)`, and the same for `tools`. Call `rmSync` in `finally`.
- Do not run `git init` in the fixture. On the base the new test fails with git's "not a git repository" error from `lintTrackedUids`. That is the expected red.

(2) LEAD-412, in `produce()` (line 529):
- Right after reading `page`, add `const covered = coveredFiles(page); if (covered.length === 0) throw new Error(`model-receipts: ${SKILL}/${row.coverage} names no ${SRC}/ file above its ## Sync history heading`);`. The diff then passes `...covered`.
- Pin: import `produce`. Under a tmp root, write `.agents/skills/scrapkeep-verify-formal/references/coverage.md` as ``No source path here.\n\n## Sync history\n\n- `sketches/core-loop/src/core/flow.gd` synced at `abc1234`\n``.
- Assert that `produce("run-always-ends", { root: tmp, head: "h", java: "/nonexistent", jar: "x", workers: 1, minutes: 1 })` throws `/references\/coverage\.md names no sketches\/core-loop\/src\/ file/`. On the base it throws "Not a git repository".

(3) LEAD-413:
- The `citedNames` pattern becomes ``/`(?:[a-z_]\w*\.)*(?!gd`)([a-z][a-z0-9_]*)(?:\(\))?`/g``.
- In the name-check test (line 265), add an assertion that the probe line gives `["dead"]`, and add "a .gd file name and an engine call" to the test's title.
- In SKILL.md line 16, replace the second sentence with: "A cited name is any underscore-led name, and any backticked lower-case name (letters, digits and underscores), plain call such as `dead()`, or last part of a lower-case dotted name such as `ctx.flow.in_play()`, that follows a backticked `sketches/core-loop/src/` path on the same coverage-page line; a backticked file name such as flow.gd and an engine call such as `Engine.time_scale` are not read." Keep flow.gd unbackticked: in backticks, `check:skills` and `check:docs` fail on "path does not exist: flow.gd".
- Before you edit, write `artifacts/local/g69-cited.mjs`. It prints `citedNames` of each of the 11 `ROWS` specs and coverage pages, 22 texts in all. Save its output on the base and again after the change. `diff` must be empty.

The old forms must be gone: `git grep -n -F '[A-Za-z_]\w*\.' -- scripts/gate/model-receipts.mjs`, `git grep -n -F '...coveredFiles(page)' -- scripts/gate` and `git grep -n -F 'the last part of a backticked dotted' -- .agents` each find 0.

Leave these alone:
- `scripts/lib/walk.mjs`.
- CONTRIBUTING's L28 clause. It stays true, because no addons folder exists under `src`, `tests` or `tools`.
- The addons skip for other rules. The lead scopes it to L28.
- `scripts/ledger-audit.mjs`. It is not owned, and the Gate logs it.
- `scripts/sketch-lint.baseline.json`, which C34 owns.

The pull request text says that a capital-led qualified call such as `RunStore.save_run()` is no longer read, and that 0 such calls occur today.
