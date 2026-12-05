**Why.** `CONTRIBUTING.md` ("Editing conventions") keeps a comment only when it notes an outside Godot, OS, driver or hardware quirk or when it is a header a tool reads. No check enforces that yet. LEAD-170 removes the rest slice by slice and then turns on a lint rule that has no list of exceptions. The letters a, b, c and r are done, and T32 has the p tests except `park_`. The 111 files `sketches/core-loop/tests/e*.gd` and `i*.gd` hold 1,133 comment lines the codemod deletes, in 99 of the files, and it refuses none. No other test, Node script, `DEVICES.md` or `CONTRIBUTING.md` sentence, `KNOWN-FAILING.tsv` row or `tests/QUARANTINE.tsv` row reads those comments. One design page cites one of them by line number: `design-v3/pilots/rivet.md:352` cites `enemy_rivet_test.gd:6-9`.

**The parts, as the check settles them.** The cite in `pilots/rivet.md` is the stated exception to the rule against editing dated design specs for this unit: that page is not listed in `scripts/ci/dated-records.json`, and you change only that cite. The pin's dry-run prints one `total` line for each of the 111 files and no grand total; add the per-file counts yourself. Your base must be a gate tip that already contains G52's merge. Before you push for CI, check that `git merge-base --is-ancestor <G52 merge commit> HEAD` exits 0. Pin first: on the base, `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/e*.gd sketches/core-loop/tests/i*.gd` reports 1,133 deletions across 99 files with 0 refused. When you are done it must report 0, and `npm run check:token-diff -- --base origin/entropy/gate` must exit 0. Those two commands are the guard.

**Commit 1** writes the 7 quirk tags and changes no token. Each tag is a whole line, `# quirk: <one sentence>`, ending in '.', '!' or '?'; a tag without that ending makes the judge keep the next comment line. Delete the rest of each old block.
- `enemy_swatter_asset_test.gd:244`: Godot's default mesh compression quantizes these vertices by about 0.1 mm.
- `enemy_winch_drone_asset_test.gd:310`: Godot stores mesh vertex colours in 8-bit channels after GLB import.
- `enemy_reactor_asset_test.gd:213`: Godot imports GLB vertex colours as linear values.
- `enemy_mag_trapper_windup_test.gd:14` and `enemy_plated_brute_windup_test.gd:61` each get the same tag: Godot stores transforms in float32, so a pose read back is this close to the value written.
- `enemy_deflector_windup_test.gd:231-232`: Jolt's body ids survive a Game replacement in one process, so each trace runs in a fresh process.
- `enemy_motion_test.gd:215-217`: the first surface a fade sends to Godot's blended pass makes the renderer build pipelines while the frame waits.

Tag nothing else. The other 16 lines from `--candidates` describe the project or repeat the code.

**Commit 2.** From the repository root, run `node scripts/strip-comments.mjs sketches/core-loop/tests/e*.gd sketches/core-loop/tests/i*.gd`. Expect about 1,123 deletions, and give the exact number in the PR. In the same commit, change `rivet.md:352`'s `(`enemy_rivet_test.gd:6-9`)` to `(`HOLDERS` in `enemy_rivet_test.gd`)` and keep the table row on one line.

**C28 shares `invariant_guards_test.gd`.** C28 rewrites line 154 (`Parts._run_ref`) and the line-12 preload; T35 deletes lines 3-4, 134 and 201-202. If C28 has landed, merge `origin/entropy/gate` and rerun the codemod. Never resolve a conflict by keeping old comment lines.

**Leave alone, with reasons.**
- The five line-1 `# smoke:` headers stay byte for byte. Any edit changes the header G52 compares, so G52 would run that test again.
- `experimental_live_game_test.gd` has no comment to delete.
- `sketch-fast.test.mjs`'s `--comment-readers` test stays: 12 rows still differ after this slice.
- The timing rows and `DEVICES.md` "Pins" are T32's and T34's.
