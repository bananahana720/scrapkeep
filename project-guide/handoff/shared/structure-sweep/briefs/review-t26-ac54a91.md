You are the independent reviewer of one pull request in the Scrapkeep repository (GitHub `bananahana720/scrapkeep`). Scrapkeep is a Godot 4.7.2 GDScript game under `sketches/core-loop` with a Node toolchain under `scripts/`. You did not write this change and you have not seen the writer's reasoning. Judge the diff against what the unit was asked to do, below.

## Hard limits

- Write nothing. Use read-only git only (`git fetch`, `git show`, `git diff`, `git log`, `git grep <pattern> <commit> -- <path>`, `git ls-tree`, `git merge-tree`). Do not check out, switch, stash, commit, push, edit a file, comment on the pull request or start a sub-agent. Other sessions share this checkout.
- Do not run Godot, `npm run sketch:fast` or any test. The coordinator runs them when it merges. Read the code.
- On this Mac `git grep -E` does not honour `\b`; write patterns without it.

## What to review

Pull request 1490 (https://github.com/bananahana720/scrapkeep/pull/1490), unit T26, branch `origin/entropy/t26-colour-cvd-ring-in-tree`, head `ac54a916a9d7ab00f5544f2d4173376acb72503e`. Run `git fetch origin` and check that `git rev-parse origin/entropy/t26-colour-cvd-ring-in-tree` prints that head; if it does not, say so and review what is there. The unit's own change is `git diff 36dcb62ca58c7c62c374dc08d747cdbf8d1eaac4 ac54a916a9d7ab00f5544f2d4173376acb72503e`; if the head contains merges of the integration branch, read the unit's change as `git diff 36dcb62ca58c7c62c374dc08d747cdbf8d1eaac4...ac54a916a9d7ab00f5544f2d4173376acb72503e` and `git log --first-parent 36dcb62ca58c7c62c374dc08d747cdbf8d1eaac4..ac54a916a9d7ab00f5544f2d4173376acb72503e` so that other units' landed work is not judged as this unit's. The integration branch is `origin/entropy/gate`, now at `36dcb62ca58c7c62c374dc08d747cdbf8d1eaac4`.

## What the unit was asked to do

The words below are the writer's instructions, copied unchanged. Lines that tell the writer how to set up or what to run are not for you; the description of the change and "Done looks like" are what you judge against.

LEAD-346. `sketches/core-loop/tests/colour_cvd_test.gd` builds warning rings through `Telegraph.ring` during `_initialize`, before the root is inside the scene tree. The ring's build and `WarningBound._merge` then read `global_transform` outside the tree, and the test prints 15 `!is_inside_tree()` error lines while all 25 checks pass. CI's error-line rule fails any pull request that picks the test (it failed pull request 1489), and main prints the same lines. The known-failing ledger refuses a red-on-main row that excuses error lines alone, so the test must stop printing them.

Change only `tests/colour_cvd_test.gd`: let one frame pass before the test builds its world and rings, so the rings build inside the tree. Change no source file, no check, label or expected value, and add no comment.

Done looks like: the test passes its 25 checks and prints no `ERROR` line from a script (engine leak lines at exit are outside this unit), alone and under the warm batch driver.

Rules that bind every unit: when a new call or a new home replaces an old one, every caller moves in the same commit and the old one is deleted, with no forwarding copy left behind; no code comment is added (only tool-read lines and engine quirk notes are allowed); no test is deleted or weakened, and a test changes only to follow a moved or renamed call; no `package.json` is edited unless the instructions above say Andrew approved it; every new `.gd` file has a tracked `.gd.uid` beside it; `scripts/sketch-lint.baseline.json` gains no entry.

## What to check, at least

1. **Behaviour is unchanged.** For every moved or renamed function the body is the same; for every new call, compare what each caller read or did before with what it gets now, for every input: same value, same object (not a copy) where the caller keeps or mutates it, same order of side effects and signals.
2. **No caller was missed.** For each old name, search the head for remaining uses in `src/`, `tests/`, `tools/`, `scripts/`, `.tscn` and `.tres` files and string calls (`call("name"`, `has_method("name"`, `Callable(x, "name")`, `get("name")`), including uses through an alias (a `const X := preload(...)` under another name) or `load("...")` at run time. A missed caller is a blocking issue because it fails only at run time.
3. **Names.** A new public name does not collide with a member of the same class, a subclass, a parent or a test double, and does not shadow a local variable or parameter in a way that changes meaning.
4. **Nothing is left behind and nothing is forced.** No forwarding copy, no dead code the change orphaned, no new layer that only passes calls through, no file split whose new file calls back into its parent for most of its work. Where the writer left an item with a reason, say whether the reason holds.
5. **The guard** (if the unit adds or extends one) fails on the old form, cannot pass by matching nothing (check its patterns against the head), and its allowed lists can only shrink. For every check, guard or tool the unit adds, name each way it could report a pass without having checked: an input that does not exist or is misspelt, a read that failed (a file, a git call, a fetch), an empty list. One that passes in any of those cases is a blocking issue; it must fail and say why.
6. **Formal models.** `.agents/skills/scrapkeep-verify-formal/SKILL.md` lists the files covered by a formal model. The models were not run. Say exactly which lines of covered files this unit changed and whether any of them changes how the modelled state is read, stepped, held or ended.
7. **Scope.** List every file the unit changed outside the area its instructions name, and whether a rename or a moved path forces each.
8. **Fit with the integration branch.** Run `git merge-tree --write-tree 36dcb62ca58c7c62c374dc08d747cdbf8d1eaac4 ac54a916a9d7ab00f5544f2d4173376acb72503e` (it writes no branch and touches no file in the checkout) and report any conflict. Look for a caller of an old name that exists at `36dcb62ca58c7c62c374dc08d747cdbf8d1eaac4` but not in the unit's diff, because a clean merge would leave it broken, and for a name this unit uses that a landed unit moved.
- The Gate wrote this unit itself (no writer brief); the pull request text is the brief. Judge it as a writer's unit.
- Check that `await process_frame` turns `_initialize` into a coroutine safely under both the solo runner and the warm batch driver (`tools/test_batch_driver.gd`): the test must still reach `quit(_t.verdict())` once, and the batch driver must wait for it. `tests/warning_bound_containment_test.gd` awaits `process_frame` in `_initialize` already; say whether that is evidence the driver handles it.
- Check that no check now reads a different value because a frame passed (the earlier checks run before the await; the ring checks after it read the same rings, now built inside the tree).
- Say whether any other test that builds telegraphs or warning bounds in `_initialize` before a frame passes prints the same `!is_inside_tree()` error, by reading their sources (no need to run them).


## Report

Lead with `VERDICT: PASS` or `VERDICT: FAIL`. Then, apart from each other: blocking issues (each with the file, the function or a `git grep` pattern that finds it, and what is wrong), and notes (things that do not block). For each note that is a small fix, say whether the coordinator can apply it while merging without another review. End with a receipt: your model and effort, the commits you checked, your method, and what you did not do. Write for a reader who has not seen this brief: plain words, full file paths, no shorthand.
