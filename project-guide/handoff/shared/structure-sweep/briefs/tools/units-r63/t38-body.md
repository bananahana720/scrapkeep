**Why.** The rule in `CONTRIBUTING.md` ("Editing conventions") keeps a comment only when a tool reads it or when it notes a Godot, operating system, driver or hardware quirk. LEAD-170 strips the tests in slices and then turns on a lint rule with no exception list. This slice comes after T35's e and i slice. It covers `sketches/core-loop/tests/f*_test.gd` and `g*_test.gd`, 59 files. On the gate tip 083c17030, `node scripts/strip-comments.mjs --dry-run` over those files would delete 597 comment lines in 39 files and refuses none. No test outside the slice reads these comments, and no live page or script does either. The four frozen surveys and `DESIGN-NOTES.md` cite only code lines or check ids, and those stay in the `t.check` labels.

**The parts, as the check settles them.** Pin first: on the base, the dry-run over the two globs reports 597 lines in 39 files. That number is the red. `npm run check:token-diff -- --base 083c17030dfda7597cc5c09e1bcb1e21a449e807` (or `HEAD~1` for commit 2 alone; use `origin/entropy/gate` only after you merge a newer tip) is the guard against a code change, and both commits must print identical.

**Commit 1** tags the eight quirk notes with the file edit tool. Replace each block with one whole-line `# quirk: <sentence>.` at that block's indent. Each tag must end in a full stop, or the judge keeps the next comment. The blocks:
- `first_warm_test.gd` lines 116-117
- `foley_audio_test.gd` lines 66-68
- `fx_library_test.gd` lines 3-6
- `ground_slump_game_test.gd` line 45 (three tabs, inside the lambda) and lines 109-111
- `field_tips_test.gd` lines 88-89
- `first_steps_hook_test.gd` lines 50-51
- `find_in_fight_test.gd` lines 63-64, at column 0

Use the sentences in the scope page `scope-r63-t38.md`. Expect 7 files, +8 and −19 lines.

**Commit 2** runs `node scripts/strip-comments.mjs sketches/core-loop/tests/f*_test.gd sketches/core-loop/tests/g*_test.gd`, which deletes 578. Six code lines in `grapple_muts_test.gd` lose a trailing comment: `tip_local`, `mid_spot`, `choose_class(0)`, `_sim(30)`, `_sim(25)` and `_sim(6)`. Their code stays exactly as it is. Net against the base: 39 files, +14 and −632.

**Proof the old form is gone.** A second dry-run reports 0 for every file. `git grep -n -P '^\s*#' -- 'sketches/core-loop/tests/f*_test.gd' 'sketches/core-loop/tests/g*_test.gd'` gives exactly 14 lines: 8 `# quirk:`, 4 `# smoke:` on line 1 and 2 `# fast-lane sources:` on line 2. `node scripts/sketch-fast.mjs --comment-readers` prints 10 of 1619 before and after, with no f or g row. It exits 1 both times.

**Leave, with reasons:**
- Strip the Blender-axis notes in `grapple_muts_test.gd` and `grapple_rigs_test.gd`. The note at `grapple_rigs_test.gd:327` contradicts its own code, and the check labels already name the axes.
- Leave the six headers byte for byte, including the long first line of `fua_boss_pickup_failure_test.gd`. Unit G52 compares headers, so any edit makes the test run again.
- Leave the 20 files that delete 0.
- Leave the frozen Markdown cites, the `find_in_fight_test` row in `KNOWN-FAILING.tsv` and the `--comment-readers` CLI test in `sketch-fast.test.mjs`. This slice does not change its exit status.
- Edit no file outside the 39.
