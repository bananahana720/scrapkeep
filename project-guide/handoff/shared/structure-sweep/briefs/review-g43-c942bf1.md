You are the independent reviewer of one pull request in the Scrapkeep repository (GitHub `bananahana720/scrapkeep`). Scrapkeep is a Godot 4.7.2 GDScript game under `sketches/core-loop` with a Node toolchain under `scripts/`. You did not write this change and you have not seen the writer's reasoning. Judge the diff against what the unit was asked to do, below.

## Hard limits

- Write nothing. Use read-only git only (`git fetch`, `git show`, `git diff`, `git log`, `git grep <pattern> <commit> -- <path>`, `git ls-tree`, `git merge-tree`). Do not check out, switch, stash, commit, push, edit a file, comment on the pull request or start a sub-agent. Other sessions share this checkout.
- Do not run Godot, `npm run sketch:fast` or any test. The coordinator runs them when it merges. Read the code.
- On this Mac `git grep -E` does not honour `\b`; write patterns without it.

## What to review

Pull request 1479 (https://github.com/bananahana720/scrapkeep/pull/1479), unit G43, branch `origin/entropy/g43-pool-kind-letters`, head `c942bf1c9cd67583e7cde96dbf2397a52141d8c7`. Run `git fetch origin` and check that `git rev-parse origin/entropy/g43-pool-kind-letters` prints that head; if it does not, say so and review what is there. The unit's own change is `git diff 90989727c64e95e7b8901156fa31d1e6e336d782 c942bf1c9cd67583e7cde96dbf2397a52141d8c7`; if the head contains merges of the integration branch, read the unit's change as `git diff 90989727c64e95e7b8901156fa31d1e6e336d782...c942bf1c9cd67583e7cde96dbf2397a52141d8c7` and `git log --first-parent 90989727c64e95e7b8901156fa31d1e6e336d782..c942bf1c9cd67583e7cde96dbf2397a52141d8c7` so that other units' landed work is not judged as this unit's. The integration branch is `origin/entropy/gate`, now at `90989727c64e95e7b8901156fa31d1e6e336d782`.

## What the unit was asked to do

The words below are the writer's instructions, copied unchanged. Lines that tell the writer how to set up or what to run are not for you; the description of the change and "Done looks like" are what you judge against.

- `scripts/structure-sweep.mjs`: read the letters from the first table after the line that starts "The kind letters", and stop at the end of that table, so a later table on the page adds no letter. For each pool row, every letter of its kind, split on `+`, must be in that set; an empty kind is refused. A page with no such table gives one page finding and no per-row kind findings.
- `scripts/structure-sweep.test.mjs`: the test helper gives each row a kind and each test page a kind table; one new case covers a defined pair, an undefined letter, an undefined second letter, an empty kind, a later table whose first column holds an undefined letter, and a page with no table.
- `AGENTS.md` rule 6's row of the enforcement table and the sweep page's line above the kind table name the new check.
- No other file changes. No comment is added.

Rules that bind every unit: when a new call or a new home replaces an old one, every caller moves in the same commit and the old one is deleted, with no forwarding copy left behind; no code comment is added (only tool-read lines and engine quirk notes are allowed); no test is deleted or weakened, and a test changes only to follow a moved or renamed call; no `package.json` is edited unless the instructions above say Andrew approved it; every new `.gd` file has a tracked `.gd.uid` beside it; `scripts/sketch-lint.baseline.json` gains no entry.

## What to check, at least

1. **Behaviour is unchanged.** For every moved or renamed function the body is the same; for every new call, compare what each caller read or did before with what it gets now, for every input: same value, same object (not a copy) where the caller keeps or mutates it, same order of side effects and signals.
2. **No caller was missed.** For each old name, search the head for remaining uses in `src/`, `tests/`, `tools/`, `scripts/`, `.tscn` and `.tres` files and string calls (`call("name"`, `has_method("name"`, `Callable(x, "name")`, `get("name")`), including uses through an alias (a `const X := preload(...)` under another name) or `load("...")` at run time. A missed caller is a blocking issue because it fails only at run time.
3. **Names.** A new public name does not collide with a member of the same class, a subclass, a parent or a test double, and does not shadow a local variable or parameter in a way that changes meaning.
4. **Nothing is left behind and nothing is forced.** No forwarding copy, no dead code the change orphaned, no new layer that only passes calls through, no file split whose new file calls back into its parent for most of its work. Where the writer left an item with a reason, say whether the reason holds.
5. **The guard** (if the unit adds or extends one) fails on the old form, cannot pass by matching nothing (check its patterns against the head), and its allowed lists can only shrink. For every check, guard or tool the unit adds, name each way it could report a pass without having checked: an input that does not exist or is misspelt, a read that failed (a file, a git call, a fetch), an empty list. One that passes in any of those cases is a blocking issue; it must fail and say why.
6. **Formal models.** `.agents/skills/scrapkeep-verify-formal/SKILL.md` lists the files covered by a formal model. The models were not run. Say exactly which lines of covered files this unit changed and whether any of them changes how the modelled state is read, stepped, held or ended.
7. **Scope.** List every file the unit changed outside the area its instructions name, and whether a rename or a moved path forces each.
8. **Fit with the integration branch.** Run `git merge-tree --write-tree 90989727c64e95e7b8901156fa31d1e6e336d782 c942bf1c9cd67583e7cde96dbf2397a52141d8c7` (it writes no branch and touches no file in the checkout) and report any conflict. Look for a caller of an old name that exists at `90989727c64e95e7b8901156fa31d1e6e336d782` but not in the unit's diff, because a clean merge would leave it broken, and for a name this unit uses that a landed unit moved.
Gate notes for this review:
- This unit was written by the Gate session itself (Claude Opus 5.5, high), so the review is the only independent read. Its brief is `r54-g43.md`, written after the change; judge the change against it and against the sweep page's own rules.
- Check the table reader in `kindLetters`: it must take only the table right after the "The kind letters" line, stop at that table's end (a blank line or any line that does not start with `|`), and skip the header and separator rows. Check what happens if the heading line text appears earlier on the page (for example in prose), and whether that could make the check read the wrong table or pass on nothing.
- Check that an empty kind is refused (`"".split("+")` gives `[""]`), and that no existing pool row on the head is refused.
- Check that the missing-table finding cannot hide the per-row findings in a way that lets a broken pool pass: the page is generated together with the pool, so a page without the table already fails.
- The records commit 90989727c, already on the tip, changed the pool kinds; this unit's diff touches only the four files in its brief.


## Report

Lead with `VERDICT: PASS` or `VERDICT: FAIL`. Then, apart from each other: blocking issues (each with the file, the function or a `git grep` pattern that finds it, and what is wrong), and notes (things that do not block). For each note that is a small fix, say whether the coordinator can apply it while merging without another review. End with a receipt: your model and effort, the commits you checked, your method, and what you did not do. Write for a reader who has not seen this brief: plain words, full file paths, no shorthand.
