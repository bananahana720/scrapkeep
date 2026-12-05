**Why.** These 34 files still hold comments that the rule in `CONTRIBUTING.md` ("Editing conventions") does not allow. At the base, `node scripts/strip-comments.mjs --dry-run` over them deletes 699 lines in 31 files and refuses none. This is the last `.gd` slice before the lint rule with no list (LEAD-170). src/boss/boss.gd is the last src file with comments. Its 4 lines above `func _step_trail` (lines 758-761) sit inside the text whose SHA-256 `BASE_LOGIC_SHA` pins in tests/boss_pickup_asset_test.gd. That test slices from `func _spawn_pickup` to the next "\nfunc " and cuts out the mesh block, so the strip and the re-pin must share one commit (hard limit 6). One cited line also goes stale: docs/promises/W1-141.md row c2 cites `tests/park_park_dam_test.gd:48`, which moves to line 21.

**The parts, as the check settles them.** Before the first write, run `git diff --name-only <base> origin/<G61's branch, if still open> -- sketches/core-loop/tests/trees` and stop if it prints anything. G61 had landed at a22b12e4c without touching the folder.

Commit 1 changes `sketches/core-loop/tests/trees/child_runs.gd` only (+1/-1). Use the file edit tool to find the line `# A child that never started (pid -1) must not reach waitpid(-1) or kill(-1).` directly above `r["live"] = r["pid"] > 0` in `run_launched` (line 119). Replace it with one whole line that keeps the three tabs: `# quirk: Godot hands the pid straight to POSIX waitpid and kill, where -1 means any child and every process, so a child that never started is never polled or killed.` Leave the identical line 25 in `run` for the codemod. Its guard `r["pid"] > 0 and` can never be false, because `_start` returns `"live": pid > 0` (line 197).

Commit 2: run `node scripts/strip-comments.mjs` over `tests/park_[h-p]*_test.gd` (first confirm `ls` counts 27), `tests/trees/*.gd`, table_invariants_test.gd and test_batch_reset_test.gd. That is 33 files. Expect 694 deleted in 30 files, 0 refused. `npm run check:token-diff -- --base <base>` prints identical. In the same commit, replace `` `tests/park_park_dam_test.gd:48` `` in W1-141.md with `` `SIGHT_SHARE` in `tests/park_park_dam_test.gd` ``. scripts/ci/dated-records.json does not list that page.

Commit 3, pinning first: strip boss.gd with the codemod (4 lines). Run boss_pickup_asset_test directly in Godot and see it fail on "pickup logic outside mesh construction unchanged". Recompute the hash with a Node script under artifacts/local that copies the test's slicing. On the base boss.gd it must print 5484caf7…, and on the stripped one 6ff125fb29f803add07ffd6080cdc6396e56632b8fddce2882604ea640bfbe3e. Set `BASE_LOGIC_SHA` to the new value and see the test pass. This changes only the value of an exact text-equality check. The new value must catch the same fault: change `"age": 0.0` to `"age": 0.5` in `_spawn_pickup`'s `_pickups.append`, see the test red, then run `git checkout -- sketches/core-loop/src/boss/boss.gd`. At the head, token-diff prints exactly one line, the STRING change at boss_pickup_asset_test.gd:8, and exits 1.

Proof it is gone: the dry-run over the 34 files deletes 0. `git grep -h -P '^\s*#'` over them prints 3 lines (697 at base). Each of these finds nothing: `git grep -n 'must not reach waitpid'`, `git grep -n 5484caf7`, `git grep -n -i -P 'quirk:.*(warm|cold|hitch|res://)' -- sketches/core-loop`. `node scripts/sketch-fast.mjs --comment-readers` lists no slice file.

Leave these:
- The two `# smoke:` headers, which the runner reads.
- `"live": pid > 0` in `_start`, with no tag.
- The dead `r["pid"] > 0 and` on line 26. Removing it is a code change; name it in the PR.
- map-audit.md:6 and docs/decisions.tsv:507, which are dated records.
- Every boss.gd line cite.
- 1-park_dam.md:697, which records the 16 October pass.
- The path-keyed timings.json and the lint baseline.
